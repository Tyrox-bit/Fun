#include "UI/SBRJoinScreen.h"

#include "UI/BRUIInput.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Input/SEditableText.h"
#include "Widgets/Layout/SBackgroundBlur.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "BRJoinScreen"

void SBRJoinScreen::Construct(const FArguments& InArgs)
{
	Address = InArgs._LastAddress;
	OnJoin = InArgs._OnJoin;
	OnBack = InArgs._OnBack;

	ChildSlot
	[
		SNew(SOverlay)
		+ SOverlay::Slot()[SNew(SBackgroundBlur).BlurStrength(14.f)]
		+ SOverlay::Slot()[SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(FLinearColor(FColor(8, 8, 7, 204)))]
		+ SOverlay::Slot().VAlign(VAlign_Top).HAlign(HAlign_Left).Padding(FBRUIStyle::MarginX, FBRUIStyle::MarginY, 0.f, 0.f)
		[
			SNew(SBox).WidthOverride(760.f)
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight()[BRUI::Mono(LOCTEXT("Crumb", "Main / Join a party"), FBRUIStyle::Paper3())]
				+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 64.f)
				[
					SNew(STextBlock)
					.Text(LOCTEXT("Title", "Join a party"))
					.Font(FBRUIStyle::Font(EBRFont::CondSemiBold, 46.f, 0.22f))
					.TransformPolicy(ETextTransformPolicy::ToUpper)
					.ColorAndOpacity(FBRUIStyle::Paper())
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 0.f, 0.f, 12.f)[BRUI::Mono(LOCTEXT("HostAddress", "Host address"), FBRUIStyle::Paper3())]
				+ SVerticalBox::Slot().AutoHeight()
				[
					SNew(SBorder)
					.BorderImage(FBRUIStyle::Outline())
					.Padding(FMargin(24.f, 18.f))
					[
						SAssignNew(Entry, SEditableText)
						.Text(FText::FromString(Address))
						.Font(FBRUIStyle::Font(EBRFont::MonoMedium, 30.f, 0.12f))
						.ColorAndOpacity(FBRUIStyle::Paper())
						.HintText(LOCTEXT("Hint", "192.168.1.20:7777"))
						.SelectAllTextWhenFocused(true)
						.OnTextChanged_Lambda([this](const FText& T) { Address = T.ToString().TrimStartAndEnd(); })
						.OnTextCommitted_Lambda([this](const FText& T, ETextCommit::Type Type)
						{
							Address = T.ToString().TrimStartAndEnd();
							if (Type == ETextCommit::OnEnter)
							{
								TryJoin();
							}
							else if (Type == ETextCommit::OnCleared)
							{
								// Esc inside the text field: the field consumes the key, so treat it as "back".
								OnBack.ExecuteIfBound();
							}
						})
					]
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 14.f, 0.f, 0.f)
				[
					SNew(STextBlock)
					.Visibility_Lambda([this]() { return Address.IsEmpty() || IsPlausibleAddress(Address) ? EVisibility::Hidden : EVisibility::HitTestInvisible; })
					.Text(LOCTEXT("Invalid", "That does not look like an address. Use the host's IP, optionally followed by :port."))
					.Font(FBRUIStyle::Font(EBRFont::Sans, 15.f))
					.ColorAndOpacity(FBRUIStyle::Warn())
				]
				+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 30.f, 0.f, 0.f)
				[
					SNew(STextBlock)
					.Text(LOCTEXT("Explain", "The host sees their address on the New expedition screen. On the same network that is all you need; over the internet the host has to forward UDP port 7777. Online matchmaking comes in a later update."))
					.Font(FBRUIStyle::Font(EBRFont::Sans, 16.f))
					.ColorAndOpacity(FBRUIStyle::Paper2())
					.LineHeightPercentage(1.3f)
					.AutoWrapText(true)
				]
			]
		]
		+ SOverlay::Slot().VAlign(VAlign_Bottom).Padding(FBRUIStyle::MarginX, 0.f, FBRUIStyle::MarginX, FBRUIStyle::FooterY)
		[
			SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center)
			[
				BRUI::KeyHints({ { LOCTEXT("KeyEnter", "Enter"), LOCTEXT("Connect", "Connect") }, { LOCTEXT("KeyEsc", "Esc"), LOCTEXT("Back", "Back") } })
			]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBRButton)
				.Style(EBRButtonStyle::Primary)
				.Text(LOCTEXT("JoinButton", "Connect"))
				.KeyText(LOCTEXT("EnterKey", "Enter"))
				.CanClick_Lambda([this]() { return IsPlausibleAddress(Address); })
				.OnClicked(this, &SBRJoinScreen::TryJoin)
			]
		]
	];
}

TSharedRef<SWidget> SBRJoinScreen::GetInitialFocus() const
{
	return Entry.ToSharedRef();
}

FReply SBRJoinScreen::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	if (InKeyEvent.GetKey() == EKeys::Escape || InKeyEvent.GetKey() == EKeys::Gamepad_FaceButton_Right)
	{
		OnBack.ExecuteIfBound();
		return FReply::Handled();
	}
	return SCompoundWidget::OnKeyDown(MyGeometry, InKeyEvent);
}

bool SBRJoinScreen::IsPlausibleAddress(const FString& In)
{
	if (In.IsEmpty() || In.Contains(TEXT(" ")))
	{
		return false;
	}
	FString Host = In;
	FString Port;
	if (In.Split(TEXT(":"), &Host, &Port, ESearchCase::CaseSensitive, ESearchDir::FromEnd))
	{
		if (!Port.IsNumeric())
		{
			return false;
		}
		const int32 P = FCString::Atoi(*Port);
		if (P < 1 || P > 65535)
		{
			return false;
		}
	}
	if (Host.IsEmpty())
	{
		return false;
	}
	for (const TCHAR Ch : Host)
	{
		if (!(FChar::IsAlnum(Ch) || Ch == TEXT('.') || Ch == TEXT('-')))
		{
			return false;
		}
	}
	return true;
}

void SBRJoinScreen::TryJoin()
{
	if (IsPlausibleAddress(Address))
	{
		OnJoin.ExecuteIfBound(Address);
	}
}

#undef LOCTEXT_NAMESPACE
