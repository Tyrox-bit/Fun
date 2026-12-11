#include "UI/SBRSettingsPanel.h"

#include "UI/BRUIInput.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "UI/SBRFormList.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "BRSettingsPanel"

void SBRSettingsPanel::Construct(const FArguments& InArgs)
{
	OnBack = InArgs._OnBack;

	ChildSlot
	[
		SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight()
		[
			MakeTabs()
		]
		+ SVerticalBox::Slot().FillHeight(1.f).Padding(0.f, 6.f, 0.f, 0.f)
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f)
			[
				SAssignNew(List, SBRFormList)
				.Style(EBRFormStyle::Settings)
				.Rows(BRSettings::Build(BRSettings::ETab::Graphics))
				.OnSelectionChanged_Lambda([this](int32 Index) { Row = Index; })
				.OnBack(OnBack)
			]
			+ SHorizontalBox::Slot().AutoWidth().Padding(72.f, 36.f, 0.f, 0.f)
			[
				SNew(SBox).WidthOverride(400.f)
				[
					MakeDescription()
				]
			]
		]
	];
}

TSharedRef<SWidget> SBRSettingsPanel::GetFocusTarget() const
{
	return List.ToSharedRef();
}

void SBRSettingsPanel::SetActive(bool bInActive)
{
	bActive = bInActive;
	if (List)
	{
		List->SetShowSelection(bActive);
	}
}

void SBRSettingsPanel::SelectTab(int32 Index)
{
	const int32 Count = static_cast<int32>(BRSettings::ETab::Count);
	Index = (Index % Count + Count) % Count;
	if (Index == Tab)
	{
		return;
	}
	Tab = Index;
	List->SetRows(BRSettings::Build(static_cast<BRSettings::ETab>(Tab)));
	List->SetSelected(0);
}

TSharedRef<SWidget> SBRSettingsPanel::MakeTabs()
{
	TSharedRef<SHorizontalBox> Tabs = SNew(SHorizontalBox);
	for (int32 I = 0; I < static_cast<int32>(BRSettings::ETab::Count); ++I)
	{
		Tabs->AddSlot().AutoWidth().Padding(I == 0 ? 0.f : 42.f, 0.f, 0.f, 0.f).VAlign(VAlign_Bottom)
		[
			SNew(SBorder)
			.BorderImage(FBRUIStyle::None())
			.Padding(0.f)
			.OnMouseButtonDown_Lambda([this, I](const FGeometry&, const FPointerEvent& E)
			{
				if (E.GetEffectingButton() != EKeys::LeftMouseButton)
				{
					return FReply::Unhandled();
				}
				SelectTab(I);
				return FReply::Handled();
			})
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 14.f)
				[
					SNew(STextBlock)
					.Text(BRSettings::TabName(static_cast<BRSettings::ETab>(I)))
					.Font(FBRUIStyle::Font(EBRFont::CondMedium, 17.f, 0.22f))
					.TransformPolicy(ETextTransformPolicy::ToUpper)
					.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return Tab == I ? FBRUIStyle::Paper() : FBRUIStyle::Paper3(); })
				]
				+ SVerticalBox::Slot().AutoHeight()
				[
					SNew(SBox).HeightOverride(2.f)
					[
						SNew(SImage).Image(FBRUIStyle::Solid())
						.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return Tab == I ? FBRUIStyle::Accent() : FLinearColor::Transparent; })
					]
				]
			]
		];
	}
	return SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight()[Tabs]
		+ SVerticalBox::Slot().AutoHeight()[BRUI::HRule(FBRUIStyle::Rule())];
}

TSharedRef<SWidget> SBRSettingsPanel::MakePips(TFunction<int32()> Cost)
{
	TSharedRef<SHorizontalBox> Pips = SNew(SHorizontalBox);
	for (int32 I = 0; I < 5; ++I)
	{
		Pips->AddSlot().AutoWidth().Padding(I == 0 ? 0.f : 4.f, 0.f, 0.f, 0.f).VAlign(VAlign_Center)
		[
			SNew(SBox).WidthOverride(26.f).HeightOverride(4.f)
			[
				SNew(SImage).Image(FBRUIStyle::Solid())
				.ColorAndOpacity_Lambda([Cost, I]() -> FSlateColor
				{
					const int32 C = Cost();
					if (I >= C)
					{
						return FBRUIStyle::Paper4();
					}
					return (I == C - 1 && C >= 3) ? FBRUIStyle::Accent() : FBRUIStyle::Paper2();
				})
			]
		];
	}
	return Pips;
}

TSharedRef<SWidget> SBRSettingsPanel::MakeDescription()
{
	auto Current = [this]() -> const FBRFormRow* { return List.IsValid() ? List->GetSelectedRow() : nullptr; };
	auto HasCost = [Current]() { const FBRFormRow* R = Current(); return R && (R->GpuCost >= 0 || R->VramCost >= 0); };

	auto CostRow = [this](const FText& Label, TSharedRef<SWidget> Value)
	{
		return SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBox).WidthOverride(136.f)[BRUI::Mono(Label, FBRUIStyle::Paper3())]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)[Value];
	};

	return SNew(SVerticalBox)
		.Visibility_Lambda([Current]() { return Current() ? EVisibility::SelfHitTestInvisible : EVisibility::Hidden; })
		+ SVerticalBox::Slot().AutoHeight()
		[
			BRUI::Mono(LOCTEXT("Selected", "Selected"), FBRUIStyle::Paper3())
		]
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 12.f, 0.f, 16.f)
		[
			SNew(STextBlock)
			.Text_Lambda([Current]() { const FBRFormRow* R = Current(); return R ? R->Label : FText::GetEmpty(); })
			.Font(FBRUIStyle::Font(EBRFont::CondSemiBold, 24.f, 0.16f))
			.TransformPolicy(ETextTransformPolicy::ToUpper)
			.ColorAndOpacity(FBRUIStyle::Paper())
			.AutoWrapText(true)
		]
		+ SVerticalBox::Slot().AutoHeight()
		[
			SNew(STextBlock)
			.Text_Lambda([Current]() { const FBRFormRow* R = Current(); return R ? R->Description : FText::GetEmpty(); })
			.Font(FBRUIStyle::Font(EBRFont::Sans, 16.f))
			.ColorAndOpacity(FBRUIStyle::Paper2())
			.LineHeightPercentage(1.3f)
			.AutoWrapText(true)
		]
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 26.f, 0.f, 0.f)
		[
			SNew(SVerticalBox)
			.Visibility_Lambda([HasCost]() { return HasCost() ? EVisibility::SelfHitTestInvisible : EVisibility::Collapsed; })
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 22.f)
			[
				BRUI::HRule(FBRUIStyle::Rule())
			]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 10.f)
			[
				CostRow(LOCTEXT("GpuCost", "GPU cost"), MakePips([Current]() { const FBRFormRow* R = Current(); return R ? R->GpuCost : 0; }))
			]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 10.f)
			[
				CostRow(LOCTEXT("Vram", "VRAM"), MakePips([Current]() { const FBRFormRow* R = Current(); return R ? R->VramCost : 0; }))
			]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 10.f)
			[
				CostRow(LOCTEXT("Applies", "Applies"), BRUI::Mono(TAttribute<FText>::CreateLambda([Current]() { const FBRFormRow* R = Current(); return R ? R->AppliesWhen : FText::GetEmpty(); }), FBRUIStyle::Paper2()))
			]
			+ SVerticalBox::Slot().AutoHeight()
			[
				SNew(STextBlock)
				.Text(LOCTEXT("CostNote", "Relative estimates, not measurements."))
				.Font(FBRUIStyle::Font(EBRFont::Sans, 13.f))
				.ColorAndOpacity(FBRUIStyle::Paper3())
			]
		];
}

FReply SBRSettingsPanel::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	switch (BRUIInput::Classify(InKeyEvent.GetKey()))
	{
	case EBRUIKey::TabNext:
		SelectTab(Tab + 1);
		return FReply::Handled();
	case EBRUIKey::TabPrev:
		SelectTab(Tab - 1);
		return FReply::Handled();
	case EBRUIKey::Reset:
		BRSettings::ResetTab(static_cast<BRSettings::ETab>(Tab));
		return FReply::Handled();
	default:
		return SCompoundWidget::OnKeyDown(MyGeometry, InKeyEvent);
	}
}

#undef LOCTEXT_NAMESPACE
