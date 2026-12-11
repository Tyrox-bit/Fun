#include "UI/SBRMainMenu.h"

#include "Framework/Application/SlateApplication.h"
#include "GeneralProjectSettings.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "UI/SBRMenuList.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "BRMainMenu"

void SBRMainMenu::Construct(const FArguments& InArgs)
{
	OpenTime = FSlateApplication::Get().GetCurrentTime();

	const FSimpleDelegate OnNew = InArgs._OnNewExpedition;
	const FSimpleDelegate OnJoin = InArgs._OnJoin;
	const FSimpleDelegate OnSettings = InArgs._OnSettings;
	const FSimpleDelegate OnQuit = InArgs._OnQuit;

	TArray<FBRMenuItem> Items;
	Items.Add({ LOCTEXT("New", "New expedition") });
	Items.Add({ LOCTEXT("Join", "Join a party") });
	FBRMenuItem Settings{ LOCTEXT("Settings", "Settings") };
	Settings.bGapBefore = true;
	Items.Add(Settings);
	Items.Add({ LOCTEXT("Quit", "Quit") });

	const FString Version = GetDefault<UGeneralProjectSettings>()->ProjectVersion;
	const FText VersionText = FText::Format(LOCTEXT("Version", "v{0} \u00B7 pre-alpha \u00B7 not representative of final quality"), FText::FromString(Version));

	// Party: four short bars, filled for occupied slots.
	TSharedRef<SHorizontalBox> Slots = SNew(SHorizontalBox);
	const TAttribute<int32> PartySize = InArgs._PartySize;
	for (int32 I = 0; I < 4; ++I)
	{
		Slots->AddSlot().AutoWidth().Padding(I == 0 ? 0.f : 10.f, 0.f, 0.f, 0.f)
		[
			SNew(SBox).WidthOverride(40.f).HeightOverride(4.f)
			[
				SNew(SImage).Image(FBRUIStyle::Solid())
				.ColorAndOpacity_Lambda([PartySize, I]() -> FSlateColor { return I < PartySize.Get(1) ? FBRUIStyle::Paper() : FBRUIStyle::Paper4(); })
			]
		];
	}

	ChildSlot
	[
		SNew(SBorder)
		.BorderImage(FBRUIStyle::None())
		.Padding(0.f)
		.ColorAndOpacity_Lambda([this]() { return FLinearColor(1.f, 1.f, 1.f, Opacity()); })
		[
			SNew(SOverlay)
			// Shades: left (text side) and bottom (footer).
			+ SOverlay::Slot()[SNew(SImage).Image(FBRUIStyle::ScrimLeft())]
			+ SOverlay::Slot()[SNew(SImage).Image(FBRUIStyle::ScrimBottom())]

			// Live readout: the background is the real generated world, so say which one.
			+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Top).Padding(FBRUIStyle::MarginX, FBRUIStyle::MarginY, 0.f, 0.f)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 26.f, 0.f)
				[
					SNew(SBox).WidthOverride(7.f).HeightOverride(7.f)
					[
						SNew(SImage).Image(FBRUIStyle::Dot()).ColorAndOpacity(FBRUIStyle::Warn())
					]
				]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
				[
					BRUI::Mono(InArgs._LiveText, FBRUIStyle::Paper3())
				]
			]

			+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Top).Padding(0.f, FBRUIStyle::MarginY, FBRUIStyle::MarginX, 0.f)
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Right)
				[
					BRUI::Mono(TAttribute<FText>::CreateLambda([PartySize]() { return FText::Format(LOCTEXT("Party", "Party {0} / 4"), FText::AsNumber(PartySize.Get(1))); }), FBRUIStyle::Paper3())
				]
				+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Right).Padding(0.f, 14.f, 0.f, 0.f)
				[
					Slots
				]
			]

			// Title block
			+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Top).Padding(FBRUIStyle::MarginX - 4.f, 248.f, 0.f, 0.f)
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight()
				[
					SNew(STextBlock)
					.Text(LOCTEXT("Title", "BACKROOMS"))
					.Font(FBRUIStyle::Font(EBRFont::CondSemiBold, 104.f, 0.30f))
					.ColorAndOpacity(FBRUIStyle::Paper())
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 34.f, 0.f, 22.f)
				[
					SNew(SBox).WidthOverride(64.f).HeightOverride(2.f)
					[
						SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(FBRUIStyle::Accent())
					]
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(4.f, 0.f, 0.f, 0.f)
				[
					// Quoted fragment of the 2019 reply as recorded in Content/Lore (tier: secondary).
					SNew(STextBlock)
					.Text(LOCTEXT("Tagline", "\u201C\u2026approximately six hundred million square miles of randomly segmented empty rooms\u2026\u201D"))
					.Font(FBRUIStyle::Font(EBRFont::SansLight, 21.f, 0.01f))
					.ColorAndOpacity(FBRUIStyle::Paper2())
				]
			]

			// Navigation: the list's left edge is the accent bar, 32 px left of the text margin.
			+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Top).Padding(FBRUIStyle::MarginX - 32.f, 520.f, 0.f, 0.f)
			[
				SNew(SBox).WidthOverride(652.f)
				[
					SAssignNew(Nav, SBRMenuList)
					.Items(Items)
					.OnActivated_Lambda([OnNew, OnJoin, OnSettings, OnQuit](int32 Index)
					{
						switch (Index)
						{
						case 0: OnNew.ExecuteIfBound(); break;
						case 1: OnJoin.ExecuteIfBound(); break;
						case 2: OnSettings.ExecuteIfBound(); break;
						case 3: OnQuit.ExecuteIfBound(); break;
						default: break;
						}
					})
				]
			]

			+ SOverlay::Slot().VAlign(VAlign_Bottom).Padding(FBRUIStyle::MarginX, 0.f, FBRUIStyle::MarginX, FBRUIStyle::FooterY)
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Bottom)
				[
					BRUI::Mono(VersionText, FBRUIStyle::Paper3())
				]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Bottom)
				[
					BRUI::KeyHints({
						{ LOCTEXT("KeySelect", "\u2191\u2193"), LOCTEXT("Select", "Select") },
						{ LOCTEXT("KeyEnter", "Enter"), LOCTEXT("Confirm", "Confirm") } })
				]
			]
		]
	];
}

TSharedRef<SWidget> SBRMainMenu::GetInitialFocus() const
{
	return Nav.ToSharedRef();
}

float SBRMainMenu::Opacity() const
{
	const float T = FMath::Clamp(static_cast<float>(FSlateApplication::Get().GetCurrentTime() - OpenTime) / 0.9f, 0.f, 1.f);
	return T * T * (3.f - 2.f * T);
}

#undef LOCTEXT_NAMESPACE
