#pragma once

#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

class SEditableText;

DECLARE_DELEGATE_OneParam(FOnBRJoinAddress, const FString&);

/** Direct connection by address (IP or IP:port). Online matchmaking is a later update. */
class BACKROOMS_API SBRJoinScreen : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRJoinScreen) {}
		SLATE_ARGUMENT(FString, LastAddress)
		SLATE_EVENT(FOnBRJoinAddress, OnJoin)
		SLATE_EVENT(FSimpleDelegate, OnBack)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	TSharedRef<SWidget> GetInitialFocus() const;
	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;

	/** Light validation: host[:port], no spaces, port 1..65535. */
	static bool IsPlausibleAddress(const FString& Address);

private:
	void TryJoin();
	FString Address;
	TSharedPtr<SEditableText> Entry;
	FOnBRJoinAddress OnJoin;
	FSimpleDelegate OnBack;
};
