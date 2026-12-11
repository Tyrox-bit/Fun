#pragma once

#include "CoreMinimal.h"
#include "GameFramework/CharacterMovementComponent.h"
#include "BRCharacterMovementComponent.generated.h"

/**
 * Character movement with a predicted, server-authoritative sprint.
 * The sprint intent travels inside the saved move's compressed flags (FLAG_Custom_0), so the client
 * predicts it, the server replays it with the same inputs and corrects the client if they disagree.
 * No "set speed" RPC exists that a modified client could abuse.
 */
UCLASS()
class BACKROOMS_API UBRCharacterMovementComponent : public UCharacterMovementComponent
{
	GENERATED_BODY()

public:
	UBRCharacterMovementComponent();

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Backrooms|Movement", meta = (ClampMin = "0", Units = "cm/s"))
	float MaxSprintSpeed = 460.f;

	/** Sprinting only forward-ish: no backwards or pure sideways sprint (dot of velocity and facing). */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Backrooms|Movement", meta = (ClampMin = "-1", ClampMax = "1"))
	float SprintMinForwardDot = 0.5f;

	void SetWantsToSprint(bool bWants) { bWantsToSprint = bWants; }
	bool WantsToSprint() const { return bWantsToSprint; }

	UFUNCTION(BlueprintPure, Category = "Backrooms|Movement")
	bool IsSprinting() const;

	virtual float GetMaxSpeed() const override;
	virtual void UpdateFromCompressedFlags(uint8 Flags) override;
	virtual FNetworkPredictionData_Client* GetPredictionData_Client() const override;

private:
	uint8 bWantsToSprint : 1;
};

class FBRSavedMove : public FSavedMove_Character
{
public:
	using Super = FSavedMove_Character;

	virtual void Clear() override;
	virtual uint8 GetCompressedFlags() const override;
	virtual bool CanCombineWith(const FSavedMovePtr& NewMove, ACharacter* InCharacter, float MaxDelta) const override;
	virtual void SetMoveFor(ACharacter* C, float InDeltaTime, FVector const& NewAccel, FNetworkPredictionData_Client_Character& ClientData) override;
	virtual void PrepMoveFor(ACharacter* C) override;

private:
	uint8 bSavedWantsToSprint : 1 = 0;
};

class FBRNetworkPredictionData_Client : public FNetworkPredictionData_Client_Character
{
public:
	using Super = FNetworkPredictionData_Client_Character;

	explicit FBRNetworkPredictionData_Client(const UCharacterMovementComponent& ClientMovement) : Super(ClientMovement) {}
	virtual FSavedMovePtr AllocateNewMove() override;
};
