#include "UI/SBRPauseMenu.h"

#include "InputCoreTypes.h"

#include "Framework/Application/SlateApplication.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "UI/SBRMenuList.h"
#include "UI/SBRSettingsPanel.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBackgroundBlur.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "BRPauseMenu"

namespace
{
	constexpr int32 GameResume = 0, GameSettings = 1, GameLeave = 2, GameQuit = 3;
	constexpr int32 FrontSettings = 0, FrontBack = 1;
	constexpr float AsideWidth = 340.f;
	constexpr float MainLeft = 600.f;
}

void SBRPauseMenu::Construct(const FArguments& InArgs)
{
	bFrontEnd = InArgs._bFrontEnd;
	OnResume = InArgs._OnResume;
	OnLeave = InArgs._OnLeave;
	OnQuit = InArgs._OnQuit;

	TArray<FBRMenuItem> Items;
	if (bFrontEnd)
	{
		Items.Add({ LOCTEXT("Settings", "Settings") });
		Items.Add({ LOCTEXT("Back", "Back") });
	}
	else
	{
		Items.Add({ LOCTEXT("Resume", "Resume") });
		Items.Add({ LOCTEXT("Settings", "Settings") });
		FBRMenuItem Leave{ LOCTEXT("Leave", "Leave expedition") };
		Leave.bGapBefore = true;
		Leave.bDanger = true;
		Items.Add(Leave);
		FBRMenuItem Quit{ LOCTEXT("Quit", "Quit to desktop") };
		Quit.bDanger = true;
		Items.Add(Quit);
	}
	const int32 SettingsIndex = bFrontEnd ? FrontSettings : GameSettings;

	TSharedRef<SVerticalBox> Aside = SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight().Padding(32.f, 0.f, 0.f, 22.f)
		[
			BRUI::Mono(bFrontEnd ? LOCTEXT("FrontCrumb", "Main / Settings") : LOCTEXT("Paused", "Paused \u00B7 session keeps running"), FBRUIStyle::Paper3())
		]
		+ SVerticalBox::Slot().AutoHeight()
		[
			SNew(SBox).WidthOverride(AsideWidth + 32.f)
			[
				SAssignNew(Nav, SBRMenuList)
				.Items(Items)
				.ShowIndex(false)
				.FontSizePx(25.f)
				.RowHeight(54.f)
				.InitialSelection(bFrontEnd ? FrontSettings : GameResume)
				.OnActivated(this, &SBRPauseMenu::HandleActivated)
				.OnBack_Lambda([this]()
				{
					if (bFrontEnd) { OnLeave.ExecuteIfBound(); } else { OnResume.ExecuteIfBound(); }
				})
			]
		];
	if (!bFrontEnd)
	{
		Aside->AddSlot().AutoHeight().Padding(32.f, 64.f, 0.f, 0.f)
		[
			SNew(SBox).WidthOverride(AsideWidth)[MakeStatus(InArgs)]
		];
	}

	auto SettingsVisible = [this, SettingsIndex]() { return Nav.IsValid() && Nav->GetSelected() == SettingsIndex ? EVisibility::SelfHitTestInvisible : EVisibility::Hidden; };

	ChildSlot
	[
		SNew(SOverlay)
		+ SOverlay::Slot()
		[
			SNew(SBackgroundBlur).BlurStrength(14.f)
		]
		+ SOverlay::Slot()
		[
			SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(FLinearColor(FColor(8, 8, 7, 184)))
		]
		+ SOverlay::Slot().Padding(FBRUIStyle::MarginX - 32.f, FBRUIStyle::MarginY, FBRUIStyle::MarginX, 150.f)
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth()
			[
				SNew(SBox).WidthOverride(MainLeft - (FBRUIStyle::MarginX - 32.f))[Aside]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f)
			[
				SNew(SBox).Visibility_Lambda(SettingsVisible)
				[
					SAssignNew(Settings, SBRSettingsPanel)
					.OnBack(this, &SBRPauseMenu::FocusNav)
				]
			]
		]
		+ SOverlay::Slot().VAlign(VAlign_Bottom).Padding(MainLeft, 0.f, FBRUIStyle::MarginX, FBRUIStyle::FooterY)
		[
			SNew(SHorizontalBox)
			.Visibility_Lambda(SettingsVisible)
			+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
			[
				BRUI::KeyHints({
					{ LOCTEXT("KeyChange", "\u2190\u2192"), LOCTEXT("Change", "Change") },
					{ LOCTEXT("KeyTabs", "Q E"), LOCTEXT("Tabs", "Tabs") },
					{ LOCTEXT("KeyReset", "R"), LOCTEXT("Reset", "Reset tab") },
					{ LOCTEXT("KeyEsc", "Esc"), LOCTEXT("BackHint", "Back") } })
			]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				BRUI::Mono(LOCTEXT("Saved", "Changes are saved automatically"), FBRUIStyle::Paper3())
			]
		]
	];

	Settings->SetActive(false);
}

TSharedRef<SWidget> SBRPauseMenu::GetInitialFocus() const
{
	return Nav.ToSharedRef();
}

void SBRPauseMenu::FocusNav()
{
	Settings->SetActive(false);
	FSlateApplication::Get().SetKeyboardFocus(Nav, EFocusCause::SetDirectly);
}

void SBRPauseMenu::FocusSettings()
{
	Settings->SetActive(true);
	FSlateApplication::Get().SetKeyboardFocus(Settings->GetFocusTarget(), EFocusCause::SetDirectly);
}

void SBRPauseMenu::HandleActivated(int32 Index)
{
	if (bFrontEnd)
	{
		if (Index == FrontSettings) { FocusSettings(); }
		else { OnLeave.ExecuteIfBound(); }
		return;
	}
	switch (Index)
	{
	case GameResume:   OnResume.ExecuteIfBound(); break;
	case GameSettings: FocusSettings(); break;
	case GameLeave:    OnLeave.ExecuteIfBound(); break;
	case GameQuit:     OnQuit.ExecuteIfBound(); break;
	default: break;
	}
}

TSharedRef<SWidget> SBRPauseMenu::MakeStatus(const FArguments& InArgs)
{
	auto Line = [](const FText& Label, const TAttribute<FText>& Value)
	{
		return SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth()[BRUI::Mono(Label, FBRUIStyle::Paper3())]
			+ SHorizontalBox::Slot().FillWidth(1.f).HAlign(HAlign_Right)[BRUI::Mono(Value, FBRUIStyle::Paper2())];
	};
	return SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 22.f)[BRUI::HRule(FBRUIStyle::Rule())]
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 12.f)[Line(LOCTEXT("Level", "Level"), InArgs._LevelText)]
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 12.f)[Line(LOCTEXT("Canon", "Canon"), InArgs._CanonText)]
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 12.f)[Line(LOCTEXT("Seed", "Seed"), InArgs._SeedText)]
		+ SVerticalBox::Slot().AutoHeight()[Line(LOCTEXT("Time", "Time inside"), InArgs._TimeText)];
}

FReply SBRPauseMenu::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	const FKey Key = InKeyEvent.GetKey();
	if (!bFrontEnd && !InKeyEvent.IsRepeat() && (Key == EKeys::P || Key == EKeys::Gamepad_Special_Right))
	{
		OnResume.ExecuteIfBound();
		return FReply::Handled();
	}
	return SCompoundWidget::OnKeyDown(MyGeometry, InKeyEvent);
}

#undef LOCTEXT_NAMESPACE
