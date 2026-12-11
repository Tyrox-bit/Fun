#include "Player/BRCharacter.h"

#include "Camera/CameraComponent.h"
#include "Components/CapsuleComponent.h"
#include "Components/StaticMeshComponent.h"
#include "EnhancedInputComponent.h"
#include "EnhancedInputSubsystems.h"
#include "Engine/LocalPlayer.h"
#include "Engine/StaticMesh.h"
#include "GameFramework/PlayerController.h"
#include "InputAction.h"
#include "InputActionValue.h"
#include "InputMappingContext.h"
#include "InputModifiers.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "Player/BRCharacterMovementComponent.h"
#include "UObject/ConstructorHelpers.h"
#include "UI/BRUserPrefs.h"

namespace
{
	// Capsule for a ~1.76 m adult in a loose protective suit.
	constexpr float CapsuleRadius = 36.f;
	constexpr float CapsuleHalfHeight = 88.f;
	// Eye height above the floor: 162 cm standing, 108 cm crouched.
	constexpr float StandingEyeAboveCenter = 162.f - CapsuleHalfHeight;
	constexpr float CrouchedHalfHeight = 58.f;
	constexpr float CrouchedEyeAboveCenter = 108.f - CrouchedHalfHeight;
}

ABRCharacter::ABRCharacter(const FObjectInitializer& ObjectInitializer)
	: Super(ObjectInitializer.SetDefaultSubobjectClass<UBRCharacterMovementComponent>(ACharacter::CharacterMovementComponentName))
{
	PrimaryActorTick.bCanEverTick = true;

	GetCapsuleComponent()->InitCapsuleSize(CapsuleRadius, CapsuleHalfHeight);
	BaseEyeHeight = StandingEyeAboveCenter;
	CrouchedEyeHeight = CrouchedEyeAboveCenter;
	GetCharacterMovement()->SetCrouchedHalfHeight(CrouchedHalfHeight);

	bUseControllerRotationYaw = true;
	bUseControllerRotationPitch = false;
	bUseControllerRotationRoll = false;

	FirstPersonCamera = CreateDefaultSubobject<UCameraComponent>(TEXT("FirstPersonCamera"));
	FirstPersonCamera->SetupAttachment(GetCapsuleComponent());
	FirstPersonCamera->SetRelativeLocation(FVector(0.f, 0.f, BaseEyeHeight));
	FirstPersonCamera->bUsePawnControlRotation = true;
	FirstPersonCamera->SetFieldOfView(90.f);

	PlaceholderBody = CreateDefaultSubobject<UStaticMeshComponent>(TEXT("PlaceholderBody"));
	PlaceholderBody->SetupAttachment(GetCapsuleComponent());
	PlaceholderBody->SetCollisionEnabled(ECollisionEnabled::NoCollision);
	PlaceholderBody->SetOwnerNoSee(true); // the local player never sees the placeholder from inside
	PlaceholderBody->SetCastShadow(true);
	static ConstructorHelpers::FObjectFinder<UStaticMesh> CapsuleMesh(TEXT("/Engine/BasicShapes/Cylinder.Cylinder"));
	if (CapsuleMesh.Succeeded())
	{
		PlaceholderBody->SetStaticMesh(CapsuleMesh.Object);
		// Engine cylinder: 100 cm tall, 100 cm diameter, pivot at centre.
		PlaceholderBody->SetRelativeScale3D(FVector(CapsuleRadius * 2.f / 100.f, CapsuleRadius * 2.f / 100.f, CapsuleHalfHeight * 2.f / 100.f));
	}
}

void ABRCharacter::BeginPlay()
{
	Super::BeginPlay();
	ApplyUserPrefs();
	PrefsChangedHandle = FBRUserPrefs::OnChanged().AddUObject(this, &ABRCharacter::ApplyUserPrefs);
}

void ABRCharacter::EndPlay(const EEndPlayReason::Type Reason)
{
	FBRUserPrefs::OnChanged().Remove(PrefsChangedHandle);
	Super::EndPlay(Reason);
}

void ABRCharacter::ApplyUserPrefs()
{
	// Field of view is a local, per-machine preference; remote copies of this pawn are never viewed through.
	FirstPersonCamera->SetFieldOfView(FMath::Clamp(FBRUserPrefs::Get().FieldOfView, 80.f, 110.f));
}

UBRCharacterMovementComponent* ABRCharacter::GetBRMovement() const
{
	return Cast<UBRCharacterMovementComponent>(GetCharacterMovement());
}

void ABRCharacter::EnsureInputAssets()
{
	// Runtime defaults keep Phase 1 playable without any binary input assets in the repository.
	auto MakeAction = [this](const TCHAR* Name, EInputActionValueType Type) -> UInputAction*
	{
		UInputAction* A = NewObject<UInputAction>(this, Name);
		A->ValueType = Type;
		return A;
	};
	if (!MoveAction) MoveAction = MakeAction(TEXT("IA_Move"), EInputActionValueType::Axis2D);
	if (!LookAction) LookAction = MakeAction(TEXT("IA_Look"), EInputActionValueType::Axis2D);
	if (!LookGamepadAction) LookGamepadAction = MakeAction(TEXT("IA_LookGamepad"), EInputActionValueType::Axis2D);
	if (!JumpAction) JumpAction = MakeAction(TEXT("IA_Jump"), EInputActionValueType::Boolean);
	if (!SprintAction) SprintAction = MakeAction(TEXT("IA_Sprint"), EInputActionValueType::Boolean);
	if (!CrouchAction) CrouchAction = MakeAction(TEXT("IA_Crouch"), EInputActionValueType::Boolean);

	if (DefaultMappingContext)
	{
		return;
	}
	UInputMappingContext* Imc = NewObject<UInputMappingContext>(this, TEXT("IMC_Default"));
	auto Swizzle = [Imc]() { return NewObject<UInputModifierSwizzleAxis>(Imc); }; // default order YXZ: X input -> Y axis
	auto Negate = [Imc](bool bX, bool bY)
	{
		UInputModifierNegate* N = NewObject<UInputModifierNegate>(Imc);
		N->bX = bX;
		N->bY = bY;
		N->bZ = false;
		return N;
	};

	// WASD -> 2D move vector (X = right, Y = forward)
	Imc->MapKey(MoveAction, EKeys::W).Modifiers.Add(Swizzle());
	{
		FEnhancedActionKeyMapping& S = Imc->MapKey(MoveAction, EKeys::S);
		S.Modifiers.Add(Swizzle());
		S.Modifiers.Add(Negate(true, true));
	}
	Imc->MapKey(MoveAction, EKeys::A).Modifiers.Add(Negate(true, false));
	Imc->MapKey(MoveAction, EKeys::D);
	{
		FEnhancedActionKeyMapping& Stick = Imc->MapKey(MoveAction, EKeys::Gamepad_Left2D);
		Stick.Modifiers.Add(NewObject<UInputModifierDeadZone>(Imc));
	}

	Imc->MapKey(LookAction, EKeys::Mouse2D).Modifiers.Add(Negate(false, true));
	{
		FEnhancedActionKeyMapping& Stick = Imc->MapKey(LookGamepadAction, EKeys::Gamepad_Right2D);
		Stick.Modifiers.Add(NewObject<UInputModifierDeadZone>(Imc));
		Stick.Modifiers.Add(Negate(false, true));
	}

	Imc->MapKey(JumpAction, EKeys::SpaceBar);
	Imc->MapKey(JumpAction, EKeys::Gamepad_FaceButton_Bottom);
	Imc->MapKey(SprintAction, EKeys::LeftShift);
	Imc->MapKey(SprintAction, EKeys::Gamepad_LeftThumbstick);
	Imc->MapKey(CrouchAction, EKeys::LeftControl);
	Imc->MapKey(CrouchAction, EKeys::C);
	Imc->MapKey(CrouchAction, EKeys::Gamepad_FaceButton_Right);
	DefaultMappingContext = Imc;
}

void ABRCharacter::AddMappingContext()
{
	const APlayerController* PC = Cast<APlayerController>(GetController());
	if (!PC || !PC->IsLocalController())
	{
		return;
	}
	if (ULocalPlayer* LP = PC->GetLocalPlayer())
	{
		if (UEnhancedInputLocalPlayerSubsystem* Subsystem = LP->GetSubsystem<UEnhancedInputLocalPlayerSubsystem>())
		{
			EnsureInputAssets();
			Subsystem->RemoveMappingContext(DefaultMappingContext);
			Subsystem->AddMappingContext(DefaultMappingContext, 0);
		}
	}
}

void ABRCharacter::NotifyControllerChanged()
{
	Super::NotifyControllerChanged();
	AddMappingContext();
}

void ABRCharacter::SetupPlayerInputComponent(UInputComponent* PlayerInputComponent)
{
	Super::SetupPlayerInputComponent(PlayerInputComponent);
	EnsureInputAssets();

	UEnhancedInputComponent* Input = Cast<UEnhancedInputComponent>(PlayerInputComponent);
	if (!Input)
	{
		UE_LOG(LogTemp, Error, TEXT("BRCharacter requires the Enhanced Input component (see Config/DefaultInput.ini)"));
		return;
	}
	Input->BindAction(MoveAction, ETriggerEvent::Triggered, this, &ABRCharacter::Input_Move);
	Input->BindAction(LookAction, ETriggerEvent::Triggered, this, &ABRCharacter::Input_Look);
	Input->BindAction(LookGamepadAction, ETriggerEvent::Triggered, this, &ABRCharacter::Input_LookGamepad);
	Input->BindAction(JumpAction, ETriggerEvent::Started, this, &ACharacter::Jump);
	Input->BindAction(JumpAction, ETriggerEvent::Completed, this, &ACharacter::StopJumping);
	Input->BindAction(SprintAction, ETriggerEvent::Started, this, &ABRCharacter::Input_SprintStarted);
	Input->BindAction(SprintAction, ETriggerEvent::Completed, this, &ABRCharacter::Input_SprintCompleted);
	Input->BindAction(CrouchAction, ETriggerEvent::Started, this, &ABRCharacter::Input_CrouchStarted);
	Input->BindAction(CrouchAction, ETriggerEvent::Completed, this, &ABRCharacter::Input_CrouchCompleted);
	AddMappingContext();
}

void ABRCharacter::Input_Move(const FInputActionValue& Value)
{
	const FVector2D Axis = Value.Get<FVector2D>();
	if (!Controller)
	{
		return;
	}
	const FRotator Yaw(0.0, Controller->GetControlRotation().Yaw, 0.0);
	AddMovementInput(FRotationMatrix(Yaw).GetUnitAxis(EAxis::X), Axis.Y);
	AddMovementInput(FRotationMatrix(Yaw).GetUnitAxis(EAxis::Y), Axis.X);
}

void ABRCharacter::Input_Look(const FInputActionValue& Value)
{
	const FBRUserPrefs& Prefs = FBRUserPrefs::Get();
	const FVector2D Axis = Value.Get<FVector2D>() * MouseSensitivity * Prefs.MouseSensitivity;
	AddControllerYawInput(Axis.X);
	AddControllerPitchInput(Prefs.bInvertY ? -Axis.Y : Axis.Y);
}

void ABRCharacter::Input_LookGamepad(const FInputActionValue& Value)
{
	const float Dt = GetWorld() ? GetWorld()->GetDeltaSeconds() : 0.016f;
	const FBRUserPrefs& Prefs = FBRUserPrefs::Get();
	const FVector2D Axis = Value.Get<FVector2D>() * GamepadLookRateDegPerSec * Prefs.MouseSensitivity * Dt;
	AddControllerYawInput(Axis.X);
	AddControllerPitchInput(Prefs.bInvertY ? -Axis.Y : Axis.Y);
}

void ABRCharacter::Input_SprintStarted(const FInputActionValue&)
{
	if (UBRCharacterMovementComponent* Move = GetBRMovement())
	{
		Move->SetWantsToSprint(true);
	}
}

void ABRCharacter::Input_SprintCompleted(const FInputActionValue&)
{
	if (UBRCharacterMovementComponent* Move = GetBRMovement())
	{
		Move->SetWantsToSprint(false);
	}
}

void ABRCharacter::Input_CrouchStarted(const FInputActionValue&)
{
	Crouch();
}

void ABRCharacter::Input_CrouchCompleted(const FInputActionValue&)
{
	UnCrouch();
}

void ABRCharacter::OnStartCrouch(float HalfHeightAdjust, float ScaledHalfHeightAdjust)
{
	Super::OnStartCrouch(HalfHeightAdjust, ScaledHalfHeightAdjust);
	// The capsule centre just dropped by HalfHeightAdjust: keep the eye where it was and ease it down.
	CurrentEyeOffset += ScaledHalfHeightAdjust + (StandingEyeAboveCenter - CrouchedEyeAboveCenter);
}

void ABRCharacter::OnEndCrouch(float HalfHeightAdjust, float ScaledHalfHeightAdjust)
{
	Super::OnEndCrouch(HalfHeightAdjust, ScaledHalfHeightAdjust);
	CurrentEyeOffset -= ScaledHalfHeightAdjust + (StandingEyeAboveCenter - CrouchedEyeAboveCenter);
}

void ABRCharacter::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (IsLocallyControlled() && FirstPersonCamera)
	{
		CurrentEyeOffset = FMath::FInterpTo(CurrentEyeOffset, 0.f, DeltaSeconds, EyeHeightInterpSpeed);
		const float TargetEye = bIsCrouched ? CrouchedEyeHeight : BaseEyeHeight;
		FirstPersonCamera->SetRelativeLocation(FVector(0.f, 0.f, TargetEye + CurrentEyeOffset));
	}
	if (PlaceholderBody)
	{
		// Keep the placeholder body matching the current capsule (crouched/standing) for other players.
		const float Half = GetCapsuleComponent()->GetScaledCapsuleHalfHeight();
		PlaceholderBody->SetRelativeScale3D(FVector(CapsuleRadius * 2.f / 100.f, CapsuleRadius * 2.f / 100.f, Half * 2.f / 100.f));
	}
}
