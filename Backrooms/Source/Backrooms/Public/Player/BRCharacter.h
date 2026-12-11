#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Character.h"
#include "BRCharacter.generated.h"

class UCameraComponent;
class UInputAction;
class UInputMappingContext;
class UStaticMeshComponent;
class UBRCharacterMovementComponent;
struct FInputActionValue;

/**
 * Phase 1 player: responsive first-person movement (walk, sprint, crouch, jump) with replication.
 *
 * NOT yet the final character. Phase 2 replaces PlaceholderBody with the rigged hazmat skeletal mesh,
 * a full-body first-person setup (camera on the head bone with neck constraints, IK foot placement),
 * and the same mesh for remote players. The camera already sits at the real eye height of a ~1.76 m
 * person so that Level 0 is judged at the correct scale during Phase 1.
 */
UCLASS()
class BACKROOMS_API ABRCharacter : public ACharacter
{
	GENERATED_BODY()

public:
	ABRCharacter(const FObjectInitializer& ObjectInitializer);

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void SetupPlayerInputComponent(UInputComponent* PlayerInputComponent) override;
	virtual void NotifyControllerChanged() override;
	virtual void OnStartCrouch(float HalfHeightAdjust, float ScaledHalfHeightAdjust) override;
	virtual void OnEndCrouch(float HalfHeightAdjust, float ScaledHalfHeightAdjust) override;

	UFUNCTION(BlueprintPure, Category = "Backrooms|Player")
	UBRCharacterMovementComponent* GetBRMovement() const;

	/** Optional authored input assets. If left empty, equivalent defaults are created at runtime. */
	UPROPERTY(EditDefaultsOnly, Category = "Input") TObjectPtr<UInputMappingContext> DefaultMappingContext;
	UPROPERTY(EditDefaultsOnly, Category = "Input") TObjectPtr<UInputAction> MoveAction;
	UPROPERTY(EditDefaultsOnly, Category = "Input") TObjectPtr<UInputAction> LookAction;
	UPROPERTY(EditDefaultsOnly, Category = "Input") TObjectPtr<UInputAction> JumpAction;
	UPROPERTY(EditDefaultsOnly, Category = "Input") TObjectPtr<UInputAction> SprintAction;
	UPROPERTY(EditDefaultsOnly, Category = "Input") TObjectPtr<UInputAction> CrouchAction;

	UPROPERTY(EditAnywhere, Category = "Input", meta = (ClampMin = "0.01"))
	float MouseSensitivity = 0.35f;

	UPROPERTY(EditAnywhere, Category = "Input", meta = (ClampMin = "1"))
	float GamepadLookRateDegPerSec = 180.f;

	/** Eye-height smoothing when crouching (higher = snappier). */
	UPROPERTY(EditAnywhere, Category = "Camera", meta = (ClampMin = "1"))
	float EyeHeightInterpSpeed = 12.f;

protected:
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Camera")
	TObjectPtr<UCameraComponent> FirstPersonCamera;

	/** Visible to other players only. Placeholder until the Phase 2 hazmat character exists. */
	UPROPERTY(VisibleAnywhere, BlueprintReadOnly, Category = "Mesh")
	TObjectPtr<UStaticMeshComponent> PlaceholderBody;

private:
	/** Applies FBRUserPrefs (field of view). Sensitivity and invert are read per input event. */
	void ApplyUserPrefs();
	FDelegateHandle PrefsChangedHandle;

	void EnsureInputAssets();
	void AddMappingContext();

	void Input_Move(const FInputActionValue& Value);
	void Input_Look(const FInputActionValue& Value);
	void Input_LookGamepad(const FInputActionValue& Value);
	void Input_SprintStarted(const FInputActionValue& Value);
	void Input_SprintCompleted(const FInputActionValue& Value);
	void Input_CrouchStarted(const FInputActionValue& Value);
	void Input_CrouchCompleted(const FInputActionValue& Value);

	UPROPERTY(Transient)
	TObjectPtr<UInputAction> LookGamepadAction;

	float CurrentEyeOffset = 0.f; // smoothed camera Z offset relative to BaseEyeHeight
};
