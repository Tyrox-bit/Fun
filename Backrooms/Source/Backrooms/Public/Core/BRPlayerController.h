#pragma once

#include "CoreMinimal.h"
#include "GameFramework/PlayerController.h"
#include "BRPlayerController.generated.h"

UCLASS()
class BACKROOMS_API ABRPlayerController : public APlayerController
{
	GENERATED_BODY()

public:
	ABRPlayerController();

	virtual void BeginPlay() override;

	/** Prints seed, ruleset, chunk and generation info (console: BRInfo). */
	UFUNCTION(Exec)
	void BRInfo();
};
