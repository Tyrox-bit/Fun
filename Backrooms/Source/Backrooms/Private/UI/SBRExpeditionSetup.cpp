#include "UI/SBRExpeditionSetup.h"

#include "Framework/Application/SlateApplication.h"
#include "HAL/PlatformApplicationMisc.h"
#include "HAL/PlatformTime.h"
#include "Misc/DateTime.h"
#include "UI/BRFormRow.h"
#include "UI/BRUIInput.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "UI/SBRFormList.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Input/SEditableText.h"
#include "Widgets/Layout/SBackgroundBlur.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#include "BackroomsCore/Hash.h"

#define LOCTEXT_NAMESPACE "BRExpeditionSetup"

namespace
{
	FText ShortCanonName(const FBRCanonSummary& C)
	{
		return C.CanonId.IsEmpty() ? FText::FromString(C.Title) : BRUI::CanonName(C.CanonId);
	}

	EBRVerification EvidenceToTier(int32 Evidence)
	{
		return Evidence == 0 ? EBRVerification::Primary : (Evidence == 1 ? EBRVerification::Secondary : EBRVerification::Unverified);
	}

	bool ParseSeed(FString Text, int64& Out)
	{
		Text.TrimStartAndEndInline();
		Text.ReplaceInline(TEXT("_"), TEXT(""));
		if (Text.IsEmpty())
		{
			return false;
		}
		uint64 Value = 0;
		if (Text.StartsWith(TEXT("0x"), ESearchCase::IgnoreCase))
		{
			const FString Hex = Text.RightChop(2);
			if (Hex.IsEmpty() || Hex.Len() > 16)
			{
				return false;
			}
			for (const TCHAR Ch : Hex)
			{
				if (!FChar::IsHexDigit(Ch))
				{
					return false;
				}
			}
			Value = FParse::HexNumber64(*Hex);
		}
		else
		{
			for (const TCHAR Ch : Text)
			{
				if (!FChar::IsDigit(Ch))
				{
					return false;
				}
			}
			Value = FCString::Strtoui64(*Text, nullptr, 10);
		}
		Out = static_cast<int64>(Value & 0x7FFFFFFFFFFFFFFFull); // the game mode parses ?Seed= as a signed int64
		return true;
	}
}

void SBRExpeditionSetup::Construct(const FArguments& InArgs)
{
	Canons = InArgs._Canons;
	Lore = InArgs._Lore;
	PlayerName = InArgs._PlayerName;
	LocalAddress = InArgs._LocalAddress;
	OnBegin = InArgs._OnBegin;
	OnBack = InArgs._OnBack;
	NewRandomSeed();

	TArray<FBRFormRow> Rows;
	{
		FBRFormRow R;
		R.Id = TEXT("Mode");
		R.Label = LOCTEXT("Mode", "Mode");
		R.Options = { LOCTEXT("Coop", "Co-op expedition"), LOCTEXT("Solo", "Solo") };
		R.Get = [this]() { return Mode; };
		R.Set = [this](int32 V) { Mode = V; };
		R.Hint = TAttribute<FText>::CreateLambda([this]()
		{
			return Mode == 0 ? LOCTEXT("CoopHint", "You host, up to three friends join") : LOCTEXT("SoloHint", "Offline, nobody can join");
		});
		Rows.Add(MoveTemp(R));
	}
	{
		FBRFormRow R;
		R.Id = TEXT("Canon");
		R.Label = LOCTEXT("Canon", "Canon ruleset");
		for (const FBRCanonSummary& C : Canons)
		{
			R.Options.Add(ShortCanonName(C));
		}
		R.bWrap = true;
		R.Get = [this]() { return Canon; };
		R.Set = [this](int32 V) { Canon = V; };
		// The cards below already show each canon's summary; the hint explains what the choice does.
		R.Hint = LOCTEXT("CanonHint", "Decides which places, entities and exits exist");
		R.Extra = MakeCanonCards();
		Rows.Add(MoveTemp(R));
	}
	{
		FBRFormRow R;
		R.Id = TEXT("Evidence");
		R.Label = LOCTEXT("Evidence", "Evidence");
		R.Options = { LOCTEXT("EvPrimary", "Primary only"), LOCTEXT("EvSecondary", "Primary + secondary"), LOCTEXT("EvAll", "Everything") };
		R.Get = [this]() { return Evidence; };
		R.Set = [this](int32 V) { Evidence = V; };
		R.Hint = TAttribute<FText>::CreateLambda([this]()
		{
			switch (Evidence)
			{
			case 0:  return LOCTEXT("EvPrimaryHint", "Only records checked against the original source");
			case 1:  return LOCTEXT("EvSecondaryHint", "Unverified content stays out");
			default: return LOCTEXT("EvAllHint", "Includes unconfirmed records, marked as such");
			}
		});
		Rows.Add(MoveTemp(R));
	}
	{
		FBRFormRow R;
		R.Id = TEXT("Seed");
		R.Label = LOCTEXT("Seed", "World seed");
		R.Options = { FText::GetEmpty(), FText::GetEmpty() }; // the arrows roll a new random seed
		R.Get = []() { return 0; };
		R.Set = [this](int32) { NewRandomSeed(); };
		R.ValueText = [this]() { return SeedText(); };
		R.Hint = LOCTEXT("SeedHint", "Same seed, same world, on every machine");
		R.Extra = MakeSeedEntry();
		Rows.Add(MoveTemp(R));
	}

	ChildSlot
	[
		SNew(SOverlay)
		+ SOverlay::Slot()[SNew(SBackgroundBlur).BlurStrength(14.f)]
		+ SOverlay::Slot()[SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(FLinearColor(FColor(8, 8, 7, 204)))]

		// Header
		+ SOverlay::Slot().VAlign(VAlign_Top).Padding(FBRUIStyle::MarginX, FBRUIStyle::MarginY, FBRUIStyle::MarginX, 0.f)
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f)
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight()[BRUI::Mono(LOCTEXT("Crumb", "Main / New expedition"), FBRUIStyle::Paper3())]
				+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
				[
					SNew(STextBlock)
					.Text(LOCTEXT("Title", "New expedition"))
					.Font(FBRUIStyle::Font(EBRFont::CondSemiBold, 46.f, 0.22f))
					.TransformPolicy(ETextTransformPolicy::ToUpper)
					.ColorAndOpacity(FBRUIStyle::Paper())
				]
			]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Bottom)
			[
				BRUI::Mono(TAttribute<FText>::CreateLambda([this]()
				{
					return Mode == 0 ? LOCTEXT("HostInfo", "Host \u00B7 listen server \u00B7 4 slots") : LOCTEXT("SoloInfo", "Solo \u00B7 offline");
				}), FBRUIStyle::Paper3())
			]
		]

		// Body: options left, party right
		+ SOverlay::Slot().VAlign(VAlign_Top).Padding(FBRUIStyle::MarginX, 252.f, FBRUIStyle::MarginX, 0.f)
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f)
			[
				SAssignNew(Form, SBRFormList)
				.Style(EBRFormStyle::Setup)
				.AcceptToggles(false)
				.Rows(MoveTemp(Rows))
				.OnBack(OnBack)
			]
			+ SHorizontalBox::Slot().AutoWidth().Padding(96.f, 0.f, 0.f, 0.f)
			[
				SNew(SBox).WidthOverride(470.f)[MakeParty()]
			]
		]

		// Footer
		+ SOverlay::Slot().VAlign(VAlign_Bottom).Padding(FBRUIStyle::MarginX, 0.f, FBRUIStyle::MarginX, FBRUIStyle::FooterY)
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 20.f)
			[
				SNew(STextBlock)
				.Visibility_Lambda([this]() { return CanBegin() ? EVisibility::Collapsed : EVisibility::HitTestInvisible; })
				.Text(LOCTEXT("CannotBegin", "No implemented place in this canon meets the evidence filter yet. Allow more evidence or choose another canon."))
				.Font(FBRUIStyle::Font(EBRFont::Sans, 16.f))
				.ColorAndOpacity(FBRUIStyle::Warn())
			]
			+ SVerticalBox::Slot().AutoHeight()
			[
				SNew(SHorizontalBox)
				+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
				[
					BRUI::KeyHints({
						{ LOCTEXT("KeyChange", "\u2190\u2192"), LOCTEXT("Change", "Change") },
						{ LOCTEXT("KeyEsc", "Esc"), LOCTEXT("Back", "Back") } })
				]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 16.f, 0.f)
				[
					SNew(SBRButton)
					.Style(EBRButtonStyle::Ghost)
					.Text(LOCTEXT("CopySeed", "Copy seed"))
					.OnClicked_Lambda([this]() { FPlatformApplicationMisc::ClipboardCopy(*SeedText().ToString()); })
				]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
				[
					SNew(SBRButton)
					.Style(EBRButtonStyle::Primary)
					.Text(LOCTEXT("Begin", "Begin expedition"))
					.KeyText(LOCTEXT("EnterKey", "Enter"))
					.CanClick(this, &SBRExpeditionSetup::CanBegin)
					.OnClicked(this, &SBRExpeditionSetup::Begin)
				]
			]
		]
	];
}

TSharedRef<SWidget> SBRExpeditionSetup::GetInitialFocus() const
{
	return Form.ToSharedRef();
}

FReply SBRExpeditionSetup::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	if (BRUIInput::Classify(InKeyEvent.GetKey()) == EBRUIKey::Accept)
	{
		Begin();
		return FReply::Handled();
	}
	return SCompoundWidget::OnKeyDown(MyGeometry, InKeyEvent);
}

FBRExpeditionConfig SBRExpeditionSetup::MakeConfig() const
{
	FBRExpeditionConfig C;
	C.bListen = Mode == 0;
	C.CanonId = Canons.IsValidIndex(Canon) ? Canons[Canon].CanonId : FString();
	C.MinTier = EvidenceToTier(Evidence);
	C.Seed = Seed;
	if (const UBRLoreSubsystem* L = Lore.Get())
	{
		C.EntryLevelId = L->FindEntryLevel(C.CanonId, C.MinTier);
	}
	return C;
}

bool SBRExpeditionSetup::CanBegin() const
{
	return !MakeConfig().EntryLevelId.IsEmpty();
}

void SBRExpeditionSetup::Begin()
{
	if (CanBegin())
	{
		OnBegin.ExecuteIfBound(MakeConfig());
	}
}

void SBRExpeditionSetup::NewRandomSeed()
{
	// 32-bit seeds: short enough to read out loud and type, still 4 billion worlds.
	const uint64 H = br::HashValues(static_cast<uint64>(FDateTime::UtcNow().GetTicks()), static_cast<uint64>(FPlatformTime::Cycles64()), static_cast<uint64>(Seed));
	Seed = static_cast<int64>(H & 0xFFFFFFFFull);
}

FText SBRExpeditionSetup::SeedText() const
{
	return FText::FromString(Seed <= 0xFFFFFFFFll ? FString::Printf(TEXT("0x%08llX"), static_cast<unsigned long long>(Seed))
		: FString::Printf(TEXT("0x%016llX"), static_cast<unsigned long long>(Seed)));
}

TSharedRef<SWidget> SBRExpeditionSetup::MakeCanonCards()
{
	TSharedRef<SHorizontalBox> Cards = SNew(SHorizontalBox);
	for (int32 I = 0; I < Canons.Num(); ++I)
	{
		const FBRCanonSummary& C = Canons[I];
		const bool bOneEntity = C.NumEntities == 1;
		const bool bOnePlace = C.NumPlaces == 1;
		Cards->AddSlot().FillWidth(1.f).Padding(I == 0 ? 0.f : 14.f, 0.f, 0.f, 0.f)
		[
			SNew(SBox).MinDesiredHeight(196.f)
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
					Canon = I;
					if (Form.IsValid())
					{
						Form->SetSelected(1);
					}
					return FReply::Handled();
				})
				[
					SNew(SOverlay)
					+ SOverlay::Slot()
					[
						SNew(SImage).Image(FBRUIStyle::Solid())
						.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return Canon == I ? FBRUIStyle::Accent(0.05f) : FBRUIStyle::Paper(0.02f); })
					]
					+ SOverlay::Slot()
					[
						SNew(SBorder)
						.BorderImage_Lambda([this, I]() { return Canon == I ? FBRUIStyle::OutlineAccent() : FBRUIStyle::OutlineRule(); })
					]
					+ SOverlay::Slot().VAlign(VAlign_Top)
					[
						SNew(SBox).HeightOverride(2.f)
						[
							SNew(SImage).Image(FBRUIStyle::Solid())
							.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return Canon == I ? FBRUIStyle::Accent() : FLinearColor::Transparent; })
						]
					]
					+ SOverlay::Slot().Padding(20.f, 20.f, 20.f, 16.f)
					[
						SNew(SVerticalBox)
						+ SVerticalBox::Slot().AutoHeight()
						[
							BRUI::TierBadge(C.BestTier)
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 12.f, 0.f, 8.f)
						[
							SNew(STextBlock)
							.Text(ShortCanonName(C))
							.Font(FBRUIStyle::Font(EBRFont::CondSemiBold, 20.f, 0.14f))
							.TransformPolicy(ETextTransformPolicy::ToUpper)
							.ColorAndOpacity(FBRUIStyle::Paper())
						]
						+ SVerticalBox::Slot().FillHeight(1.f)
						[
							SNew(STextBlock)
							.Text(FText::FromString(C.Summary))
							.Font(FBRUIStyle::Font(EBRFont::Sans, 14.f))
							.ColorAndOpacity(FBRUIStyle::Paper2())
							.LineHeightPercentage(1.15f)
							.AutoWrapText(true)
						]
						+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
						[
							SNew(SHorizontalBox)
							+ SHorizontalBox::Slot().FillWidth(1.f)
							[
								BRUI::Mono(FText::Format(bOnePlace ? LOCTEXT("OnePlace", "{0} place") : LOCTEXT("Places", "{0} places"), FText::AsNumber(C.NumPlaces)), FBRUIStyle::Paper3())
							]
							+ SHorizontalBox::Slot().AutoWidth()
							[
								BRUI::Mono(FText::Format(bOneEntity ? LOCTEXT("OneEntity", "{0} entity") : LOCTEXT("Entities", "{0} entities"), FText::AsNumber(C.NumEntities)), FBRUIStyle::Paper3())
							]
						]
					]
				]
			]
		];
	}
	return SNew(SBox).Padding(FMargin(0.f, 22.f, 0.f, 26.f))[Cards];
}

TSharedRef<SWidget> SBRExpeditionSetup::MakeSeedEntry()
{
	return SNew(SBox).Padding(FMargin(230.f, 12.f, 0.f, 18.f)) // aligned with the value column of setup rows
		[
			SNew(SBox).WidthOverride(420.f)
			[
				SNew(SBorder)
				.BorderImage(FBRUIStyle::Outline())
				.Padding(FMargin(14.f, 8.f))
				[
					SNew(SEditableText)
					.Font(FBRUIStyle::Font(EBRFont::Mono, 15.f, 0.08f))
					.ColorAndOpacity(FBRUIStyle::Paper())
					.HintText(LOCTEXT("SeedEntryHint", "Type a seed, Enter to use it (decimal or 0x\u2026)"))
					.ClearKeyboardFocusOnCommit(true)
					.OnTextCommitted_Lambda([this](const FText& Text, ETextCommit::Type Type)
					{
						int64 Parsed = 0;
						if (Type == ETextCommit::OnEnter && ParseSeed(Text.ToString(), Parsed))
						{
							Seed = Parsed;
						}
						if (Form.IsValid())
						{
							FSlateApplication::Get().SetKeyboardFocus(Form, EFocusCause::SetDirectly);
						}
					})
				]
			]
		];
}

TSharedRef<SWidget> SBRExpeditionSetup::MakeParty()
{
	auto Member = [this](int32 Index, const FText& Name, const TAttribute<FText>& State, const TAttribute<FSlateColor>& StateColor, bool bEmpty)
	{
		return SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight()[BRUI::HRule(FBRUIStyle::Rule())]
			+ SVerticalBox::Slot().AutoHeight()
			[
				SNew(SBox).HeightOverride(66.f)
				[
					SNew(SHorizontalBox)
					+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
					[
						SNew(SBox).WidthOverride(44.f)
						[
							SNew(STextBlock).Text(FText::FromString(FString::Printf(TEXT("%02d"), Index + 1)))
							.Font(FBRUIStyle::Font(EBRFont::Mono, 13.f)).ColorAndOpacity(FBRUIStyle::Paper4())
						]
					]
					+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
					[
						SNew(STextBlock).Text(Name)
						.Font(FBRUIStyle::Font(bEmpty ? EBRFont::SansLight : EBRFont::Sans, 19.f))
						.ColorAndOpacity(bEmpty ? FBRUIStyle::Paper4() : FBRUIStyle::Paper())
					]
					+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
					[
						BRUI::Mono(State, StateColor, 12.f)
					]
				]
			];
	};

	TSharedRef<SVerticalBox> Box = SNew(SVerticalBox)
		+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 18.f)[BRUI::Mono(LOCTEXT("Party", "Party"), FBRUIStyle::Paper3())]
		+ SVerticalBox::Slot().AutoHeight()
		[
			Member(0, PlayerName.IsEmpty() ? LOCTEXT("You", "You") : FText::FromString(PlayerName), LOCTEXT("Host", "\u25CF Host"), FBRUIStyle::Ok(), false)
		];
	for (int32 I = 1; I < 4; ++I)
	{
		Box->AddSlot().AutoHeight()
		[
			Member(I, LOCTEXT("Open", "Open slot"),
				TAttribute<FText>::CreateLambda([this]() { return Mode == 0 ? LOCTEXT("JoinAfter", "Joins in game") : LOCTEXT("Closed", "Closed"); }),
				FBRUIStyle::Paper3(), true)
		];
	}
	Box->AddSlot().AutoHeight()[BRUI::HRule(FBRUIStyle::Rule())];
	Box->AddSlot().AutoHeight().Padding(0.f, 34.f, 0.f, 0.f)
	[
		SNew(SBorder)
		.Visibility_Lambda([this]() { return Mode == 0 ? EVisibility::SelfHitTestInvisible : EVisibility::Collapsed; })
		.BorderImage(FBRUIStyle::Outline())
		.Padding(FMargin(24.f, 22.f))
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight()[BRUI::Mono(LOCTEXT("YourAddress", "Your address"), FBRUIStyle::Paper3())]
			+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 14.f)
			[
				SNew(STextBlock)
				.Text(FText::FromString(LocalAddress.IsEmpty() ? FString(TEXT("\u2014")) : LocalAddress))
				.Font(FBRUIStyle::Font(EBRFont::MonoMedium, 26.f, 0.12f))
				.ColorAndOpacity(FBRUIStyle::Paper())
			]
			+ SVerticalBox::Slot().AutoHeight()
			[
				SNew(STextBlock)
				.Text(LOCTEXT("AddressNote", "Friends choose Join a party and enter this address. Players outside your network need UDP port 7777 forwarded to this PC."))
				.Font(FBRUIStyle::Font(EBRFont::Sans, 14.f))
				.ColorAndOpacity(FBRUIStyle::Paper3())
				.LineHeightPercentage(1.2f)
				.AutoWrapText(true)
			]
		]
	];
	return Box;
}

#undef LOCTEXT_NAMESPACE
