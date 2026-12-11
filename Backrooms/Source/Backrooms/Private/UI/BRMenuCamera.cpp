#include "UI/BRMenuCamera.h"

#include "Camera/CameraComponent.h"
#include "Camera/PlayerCameraManager.h"
#include "Core/BRGameState.h"
#include "Engine/World.h"
#include "CollisionQueryParams.h"
#include "Engine/HitResult.h"
#include "GameFramework/PlayerController.h"
#include "World/BRLevel0WorldManager.h"

#include "BackroomsCore/Hash.h"

ABRMenuCamera::ABRMenuCamera()
{
	PrimaryActorTick.bCanEverTick = true;
	bReplicates = false;
	Camera = CreateDefaultSubobject<UCameraComponent>(TEXT("Camera"));
	Camera->SetFieldOfView(80.f);
	Camera->bConstrainAspectRatio = false;
	RootComponent = Camera;
}

void ABRMenuCamera::BeginPlay()
{
	Super::BeginPlay();
	bShotActive = StartShot();
}

bool ABRMenuCamera::StartShot()
{
	UWorld* World = GetWorld();
	ABRLevel0WorldManager* Manager = World ? ABRLevel0WorldManager::FindOrSpawn(World) : nullptr;
	const ABRGameState* GS = World ? World->GetGameState<ABRGameState>() : nullptr;
	if (!Manager || !GS || !GS->HasWorldSeed() || !Manager->EnsureInitialized())
	{
		return false;
	}

	// Deterministic sequence of shots per seed: the title screen of a given seed always looks the same.
	// A random spot often faces a wall from arm's length, so score a few candidate spots by how deep the
	// view is (line traces against the freshly built chunk collision) and keep the best one.
	constexpr int32 CandidateSpots = 4;
	constexpr int32 YawSamples = 16;
	constexpr double TraceCm = 2400.0;
	double BestScore = -1.0;
	FVector BestBase = FVector::ZeroVector;
	float BestYaw = 0.f;
	for (int32 Spot = 0; Spot < CandidateSpots; ++Spot)
	{
		const uint64 H = br::HashValues(static_cast<uint64>(GS->GetWorldSeed()), static_cast<uint64>(ShotIndex),
			static_cast<uint64>(Spot), 0x4D454E55ull /* "MENU" */);
		const int64 CellX = static_cast<int64>(H % 64) - 32;
		const int64 CellY = static_cast<int64>((H >> 16) % 64) - 32;
		const float YawOffset = static_cast<float>((H >> 32) % 360);

		const FVector Floor = Manager->CellCenterToWorld(CellX, CellY);
		Manager->EnsureChunksAround(Floor, 1);
		const FVector Eye = Floor + FVector(0.0, 0.0, 162.0);

		FCollisionQueryParams Query(SCENE_QUERY_STAT(BRMenuCameraShot), false, this);
		double Depth[YawSamples];
		for (int32 I = 0; I < YawSamples; ++I)
		{
			const float Yaw = YawOffset + 360.f * I / YawSamples;
			const FVector End = Eye + FRotator(-3.0, Yaw, 0.0).Vector() * TraceCm;
			FHitResult Hit;
			Depth[I] = World->LineTraceSingleByChannel(Hit, Eye, End, ECC_Visibility, Query) ? Hit.Distance : TraceCm;
		}
		// The pan sweeps ~50 degrees: score each direction by the shallowest of three neighbouring samples
		// so the whole sweep stays open, not just its centre.
		for (int32 I = 0; I < YawSamples; ++I)
		{
			const double Score = FMath::Min3(Depth[(I + YawSamples - 1) % YawSamples], Depth[I], Depth[(I + 1) % YawSamples]);
			if (Score > BestScore)
			{
				BestScore = Score;
				BestBase = Eye;
				BestYaw = YawOffset + 360.f * I / YawSamples;
			}
		}
	}
	++ShotIndex;

	ShotBase = BestBase;
	ShotYaw = BestYaw - 0.5f * PanDegreesPerSecond * ShotSeconds; // centre the sweep on the deepest view
	SetActorLocationAndRotation(ShotBase, FRotator(-3.0, ShotYaw, 0.0));
	ShotStart = World->GetTimeSeconds();
	bFadingOut = false;

	if (APlayerController* PC = World->GetFirstPlayerController())
	{
		if (PC->PlayerCameraManager)
		{
			PC->PlayerCameraManager->StartCameraFade(1.f, 0.f, 1.6f, FLinearColor::Black, false, false);
		}
	}
	return true;
}

void ABRMenuCamera::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	UWorld* World = GetWorld();
	if (!World)
	{
		return;
	}
	if (!bShotActive)
	{
		bShotActive = StartShot(); // the seed may arrive a few frames after BeginPlay
		return;
	}

	const float Age = static_cast<float>(World->GetTimeSeconds() - ShotStart);
	const float Yaw = ShotYaw + PanDegreesPerSecond * Age;
	// Not handheld, but not dead either: a very slow breathing drift of a few millimetres.
	const float Bob = FMath::Sin(Age * 0.45f) * 0.6f;
	SetActorLocationAndRotation(ShotBase + FVector(0.0, 0.0, Bob), FRotator(-3.0 + FMath::Sin(Age * 0.21f) * 0.4, Yaw, 0.0));

	APlayerController* PC = World->GetFirstPlayerController();
	if (!bFadingOut && Age > ShotSeconds - 1.2f && PC && PC->PlayerCameraManager)
	{
		PC->PlayerCameraManager->StartCameraFade(0.f, 1.f, 1.2f, FLinearColor::Black, false, true);
		bFadingOut = true;
	}
	if (Age > ShotSeconds)
	{
		bShotActive = StartShot();
	}
}
