#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "BRMenuCamera.generated.h"

class UCameraComponent;

/**
 * Title-screen camera: slow pans through the live, seeded Level 0 at eye height. Every shot starts on
 * a cell centre (always free: walls lie on cell edges, pillars on corners) and cuts through black.
 * Purely local and cosmetic; spawned by ABRHUD on the title screen.
 */
UCLASS(NotPlaceable)
class BACKROOMS_API ABRMenuCamera : public AActor
{
	GENERATED_BODY()

public:
	ABRMenuCamera();

	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;

	UPROPERTY(VisibleAnywhere, Category = "Backrooms")
	TObjectPtr<UCameraComponent> Camera;

	UPROPERTY(EditAnywhere, Category = "Backrooms")
	float PanDegreesPerSecond = 1.4f;

	UPROPERTY(EditAnywhere, Category = "Backrooms")
	float ShotSeconds = 36.f;

private:
	bool StartShot();

	double ShotStart = 0.0;
	FVector ShotBase = FVector::ZeroVector;
	float ShotYaw = 0.f;
	int32 ShotIndex = 0;
	bool bShotActive = false;
	bool bFadingOut = false;
};
