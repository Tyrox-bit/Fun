#include "Player/BRCharacterMovementComponent.h"

#include "GameFramework/Character.h"

UBRCharacterMovementComponent::UBRCharacterMovementComponent()
	: bWantsToSprint(false)
{
	// Responsive, grounded first-person feel: quick acceleration and braking, no ice-skating.
	MaxWalkSpeed = 270.f;
	MaxWalkSpeedCrouched = 150.f;
	MaxAcceleration = 2400.f;
	BrakingDecelerationWalking = 2200.f;
	GroundFriction = 9.f;
	BrakingFrictionFactor = 1.f;
	JumpZVelocity = 380.f;      // modest hop: a person in a protective suit, not an athlete
	AirControl = 0.15f;
	GravityScale = 1.f;
	bCanWalkOffLedgesWhenCrouching = true;
	NavAgentProps.bCanCrouch = true;
	bOrientRotationToMovement = false;
}

bool UBRCharacterMovementComponent::IsSprinting() const
{
	if (!bWantsToSprint || !IsMovingOnGround() || IsCrouching() || !CharacterOwner)
	{
		return false;
	}
	const FVector Vel2D = Velocity.GetSafeNormal2D();
	if (Vel2D.IsNearlyZero())
	{
		return false;
	}
	return FVector::DotProduct(Vel2D, CharacterOwner->GetActorForwardVector().GetSafeNormal2D()) >= SprintMinForwardDot;
}

float UBRCharacterMovementComponent::GetMaxSpeed() const
{
	if (MovementMode == MOVE_Walking && bWantsToSprint && !IsCrouching() && CharacterOwner)
	{
		// Use acceleration direction so sprint engages from standstill when moving forward.
		const FVector Dir = (Acceleration.IsNearlyZero() ? Velocity : Acceleration).GetSafeNormal2D();
		if (!Dir.IsNearlyZero() && FVector::DotProduct(Dir, CharacterOwner->GetActorForwardVector().GetSafeNormal2D()) >= SprintMinForwardDot)
		{
			return MaxSprintSpeed;
		}
	}
	return Super::GetMaxSpeed();
}

void UBRCharacterMovementComponent::UpdateFromCompressedFlags(uint8 Flags)
{
	Super::UpdateFromCompressedFlags(Flags);
	bWantsToSprint = (Flags & FSavedMove_Character::FLAG_Custom_0) != 0;
}

FNetworkPredictionData_Client* UBRCharacterMovementComponent::GetPredictionData_Client() const
{
	if (!ClientPredictionData)
	{
		UBRCharacterMovementComponent* Mutable = const_cast<UBRCharacterMovementComponent*>(this);
		Mutable->ClientPredictionData = new FBRNetworkPredictionData_Client(*this);
	}
	return ClientPredictionData;
}

void FBRSavedMove::Clear()
{
	Super::Clear();
	bSavedWantsToSprint = 0;
}

uint8 FBRSavedMove::GetCompressedFlags() const
{
	uint8 Result = Super::GetCompressedFlags();
	if (bSavedWantsToSprint)
	{
		Result |= FLAG_Custom_0;
	}
	return Result;
}

bool FBRSavedMove::CanCombineWith(const FSavedMovePtr& NewMove, ACharacter* InCharacter, float MaxDelta) const
{
	if (bSavedWantsToSprint != static_cast<const FBRSavedMove*>(NewMove.Get())->bSavedWantsToSprint)
	{
		return false;
	}
	return Super::CanCombineWith(NewMove, InCharacter, MaxDelta);
}

void FBRSavedMove::SetMoveFor(ACharacter* C, float InDeltaTime, FVector const& NewAccel, FNetworkPredictionData_Client_Character& ClientData)
{
	Super::SetMoveFor(C, InDeltaTime, NewAccel, ClientData);
	if (const UBRCharacterMovementComponent* Move = Cast<UBRCharacterMovementComponent>(C->GetCharacterMovement()))
	{
		bSavedWantsToSprint = Move->WantsToSprint() ? 1 : 0;
	}
}

void FBRSavedMove::PrepMoveFor(ACharacter* C)
{
	Super::PrepMoveFor(C);
	if (UBRCharacterMovementComponent* Move = Cast<UBRCharacterMovementComponent>(C->GetCharacterMovement()))
	{
		Move->SetWantsToSprint(bSavedWantsToSprint != 0);
	}
}

FSavedMovePtr FBRNetworkPredictionData_Client::AllocateNewMove()
{
	return FSavedMovePtr(new FBRSavedMove());
}
