#include "World/BRLevel0WorldManager.h"

#include "Core/BRGameState.h"
#include "Core/BRLog.h"
#include "Components/RectLightComponent.h"
#include "Engine/PostProcessVolume.h"
#include "Engine/World.h"
#include "EngineUtils.h"
#include "Algo/Sort.h"
#include "GameFramework/Pawn.h"
#include "GameFramework/PlayerController.h"
#include "World/BRLevel0ChunkActor.h"
#include "World/BRLevel0Kit.h"
#include "UI/BRUserPrefs.h"

static TAutoConsoleVariable<int32> CVarLevel0LightRadius(
	TEXT("br.Level0.LightRadius"), -1,
	TEXT("Overrides the rect-light radius (in chunks) around local viewers. -1 = use actor setting."));

ABRLevel0WorldManager::ABRLevel0WorldManager()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.TickGroup = TG_PrePhysics; // build floors before pawns move this frame
	bReplicates = false;
	SetCanBeDamaged(false);
	RootComponent = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
}

ABRLevel0WorldManager::~ABRLevel0WorldManager() = default;

ABRLevel0WorldManager* ABRLevel0WorldManager::FindOrSpawn(UWorld* World)
{
	if (!World)
	{
		return nullptr;
	}
	for (TActorIterator<ABRLevel0WorldManager> It(World); It; ++It)
	{
		return *It;
	}
	FActorSpawnParameters Params;
	Params.Name = TEXT("BRLevel0WorldManager");
	Params.NameMode = FActorSpawnParameters::ESpawnActorNameMode::Requested;
	return World->SpawnActor<ABRLevel0WorldManager>(ABRLevel0WorldManager::StaticClass(), FTransform::Identity, Params);
}

bool ABRLevel0WorldManager::TryInitialize()
{
	const ABRGameState* GS = GetWorld() ? GetWorld()->GetGameState<ABRGameState>() : nullptr;
	if (!GS || !GS->HasWorldSeed())
	{
		return false; // clients: wait until the seed has replicated
	}

	if (!Kit)
	{
		Kit = LoadObject<UBRLevel0Kit>(nullptr, DefaultKitPath, nullptr, LOAD_NoWarn | LOAD_Quiet);
		UE_LOG(LogBackrooms, Log, TEXT("Level 0 kit: %s"), Kit ? *Kit->GetPathName() : TEXT("none, using engine-cube fallback"));
	}

	br::FLevel0Params Params;
	Params.bCeilingSetDressing = GS->AllowsCeilingSetDressing();
	ActiveSeed = GS->GetWorldSeed();
	Generator = MakeUnique<br::FLevel0Generator>(static_cast<uint64>(ActiveSeed), Params);

	br::FStreamingParams StreamParams;
	StreamParams.LoadRadius = LoadRadius;
	StreamParams.UnloadRadius = FMath::Max(UnloadRadius, LoadRadius);
	StreamParams.MaxLoadsPerUpdate = MaxChunkBuildsPerFrame;
	StreamParams.MaxUnloadsPerUpdate = 4;
	Streamer = MakeUnique<br::FChunkStreamer>(StreamParams);

	UE_LOG(LogBackrooms, Log, TEXT("Level 0 world manager initialised: seed=%lld generation=%u netmode=%d"),
		ActiveSeed, br::GenerationVersion, static_cast<int32>(GetNetMode()));
	EnsurePostProcess();
	return true;
}

FIntPoint ABRLevel0WorldManager::WorldToChunk(const FVector& Location) const
{
	const br::FLevel0Params Defaults;
	const br::FLevel0Params& P = Generator ? Generator->Params() : Defaults;
	const double ChunkCm = P.ChunkCells * P.CellSizeMm / 10.0;
	return FIntPoint(FMath::FloorToInt32(Location.X / ChunkCm), FMath::FloorToInt32(Location.Y / ChunkCm));
}

FVector ABRLevel0WorldManager::CellCenterToWorld(int64 CellX, int64 CellY) const
{
	const br::FLevel0Params Defaults;
	const br::FLevel0Params& P = Generator ? Generator->Params() : Defaults;
	const double Cell = P.CellSizeMm / 10.0;
	return FVector((CellX + 0.5) * Cell, (CellY + 0.5) * Cell, 0.0);
}

void ABRLevel0WorldManager::SpawnChunk(const br::FChunkCoord& Coord)
{
	const FIntPoint Key(static_cast<int32>(Coord.first), static_cast<int32>(Coord.second));
	if (Chunks.Contains(Key))
	{
		return;
	}
	const br::FLevel0Chunk Data = Generator->GenerateChunk(Coord.first, Coord.second);
	const br::FLevel0Params& P = Generator->Params();
	const double ChunkCm = P.ChunkCells * P.CellSizeMm / 10.0;

	FActorSpawnParameters SpawnParams;
	SpawnParams.Owner = this;
	SpawnParams.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
	const FVector Origin(Coord.first * ChunkCm, Coord.second * ChunkCm, 0.0);
	ABRLevel0ChunkActor* Chunk = GetWorld()->SpawnActor<ABRLevel0ChunkActor>(ABRLevel0ChunkActor::StaticClass(), Origin, FRotator::ZeroRotator, SpawnParams);
	if (!Chunk)
	{
		UE_LOG(LogBackrooms, Error, TEXT("Failed to spawn Level 0 chunk (%d, %d)"), Key.X, Key.Y);
		return;
	}
#if WITH_EDITOR
	Chunk->SetActorLabel(FString::Printf(TEXT("L0_Chunk_%d_%d"), Key.X, Key.Y));
#endif
	Chunk->Build(Data, P, Kit);
	Chunks.Add(Key, Chunk);
	if (!Data.bCeilingSolved)
	{
		UE_LOG(LogBackrooms, Warning, TEXT("Chunk (%d, %d): ceiling WFC failed, deterministic fallback used"), Key.X, Key.Y);
	}
}

void ABRLevel0WorldManager::DestroyChunk(const br::FChunkCoord& Coord)
{
	const FIntPoint Key(static_cast<int32>(Coord.first), static_cast<int32>(Coord.second));
	TObjectPtr<ABRLevel0ChunkActor> Chunk;
	if (Chunks.RemoveAndCopyValue(Key, Chunk) && Chunk)
	{
		Chunk->Destroy();
	}
}

void ABRLevel0WorldManager::EnsureChunksAround(const FVector& Location, int32 Radius)
{
	if (!Generator && !TryInitialize())
	{
		return;
	}
	const FIntPoint Center = WorldToChunk(Location);
	for (int32 Dy = -Radius; Dy <= Radius; ++Dy)
	{
		for (int32 Dx = -Radius; Dx <= Radius; ++Dx)
		{
			const br::FChunkCoord Coord(Center.X + Dx, Center.Y + Dy);
			SpawnChunk(Coord);
			Streamer->MarkLoaded(Coord);
		}
	}
}

void ABRLevel0WorldManager::GatherObservers(std::vector<br::FChunkCoord>& OutAll, TArray<FIntPoint>& OutLocalViewers, TArray<FVector>& OutLocalViewPoints) const
{
	UWorld* World = GetWorld();
	for (TActorIterator<APawn> It(World); It; ++It)
	{
		const APawn* Pawn = *It;
		if (Pawn && (Pawn->IsPlayerControlled() || Pawn->GetPlayerState() != nullptr))
		{
			const FIntPoint C = WorldToChunk(Pawn->GetActorLocation());
			OutAll.emplace_back(C.X, C.Y);
		}
	}
	for (FConstPlayerControllerIterator It = World->GetPlayerControllerIterator(); It; ++It)
	{
		const APlayerController* PC = It->Get();
		if (PC && PC->IsLocalController())
		{
			FVector ViewLocation;
			FRotator ViewRotation;
			PC->GetPlayerViewPoint(ViewLocation, ViewRotation);
			const FIntPoint C = WorldToChunk(ViewLocation);
			OutLocalViewers.Add(C);
			OutLocalViewPoints.Add(ViewLocation);
			OutAll.emplace_back(C.X, C.Y); // spectators without a pawn still need a world around them
		}
	}
}

void ABRLevel0WorldManager::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!Generator && !TryInitialize())
	{
		return;
	}

	std::vector<br::FChunkCoord> Observers;
	TArray<FIntPoint> LocalViewers;
	TArray<FVector> LocalViewPoints;
	GatherObservers(Observers, LocalViewers, LocalViewPoints);

	const br::FStreamingPlan Plan = Streamer->Update(Observers);
	for (const br::FChunkCoord& C : Plan.ToUnload)
	{
		DestroyChunk(C);
	}
	for (const br::FChunkCoord& C : Plan.ToLoad)
	{
		SpawnChunk(C);
	}

	const int32 Override = CVarLevel0LightRadius.GetValueOnGameThread();
	const int32 Radius = Override >= 0 ? Override : LightRadius;
	const ABRGameState* GS = GetWorld()->GetGameState<ABRGameState>();
	const double SharedTime = GS ? GS->GetServerWorldTimeSeconds() : GetWorld()->GetTimeSeconds();
	const bool bSteadyLights = FBRUserPrefs::Get().bReduceFlicker;
	for (const TPair<FIntPoint, TObjectPtr<ABRLevel0ChunkActor>>& Pair : Chunks)
	{
		bool bNear = false;
		for (const FIntPoint& V : LocalViewers)
		{
			bNear |= FMath::Max(FMath::Abs(V.X - Pair.Key.X), FMath::Abs(V.Y - Pair.Key.Y)) <= Radius;
		}
		if (Pair.Value)
		{
			Pair.Value->SetLightsActive(bNear);
			Pair.Value->UpdateFlicker(SharedTime, bSteadyLights);
		}
	}

	// Re-ranking a few dozen lights is cheap, but toggling shadow casting re-creates render state: 5 Hz is plenty.
	const double Now = GetWorld()->GetRealTimeSeconds();
	if (Now >= NextShadowUpdateTime)
	{
		NextShadowUpdateTime = Now + 0.2;
		UpdateShadowBudget(LocalViewPoints);
	}
}

void ABRLevel0WorldManager::BeginPlay()
{
	Super::BeginPlay();
	PrefsChangedHandle = FBRUserPrefs::OnChanged().AddUObject(this, &ABRLevel0WorldManager::ApplyUserPrefs);
}

void ABRLevel0WorldManager::UpdateShadowBudget(const TArray<FVector>& LocalViewPoints)
{
	if (Kit && Kit->bTroffersCastShadows)
	{
		return; // every fixture already casts shadows
	}
	const int32 Budget = GetNetMode() == NM_DedicatedServer ? 0 : FBRUserPrefs::Get().ShadowedLampCount();

	TArray<URectLightComponent*> Candidates;
	if (Budget > 0 && LocalViewPoints.Num() > 0)
	{
		for (const TPair<FIntPoint, TObjectPtr<ABRLevel0ChunkActor>>& Pair : Chunks)
		{
			if (Pair.Value) Pair.Value->GetActiveLights(Candidates);
		}
		auto DistSq = [&LocalViewPoints](const URectLightComponent* L)
		{
			double Best = TNumericLimits<double>::Max();
			const FVector P = L->GetComponentLocation();
			for (const FVector& V : LocalViewPoints) Best = FMath::Min(Best, FVector::DistSquared(P, V));
			return Best;
		};
		const int32 Keep = FMath::Min(Budget, Candidates.Num());
		if (Keep < Candidates.Num())
		{
			// Typically 20-60 active fixtures: a full sort is cheaper than being clever.
			Algo::Sort(Candidates, [&DistSq](const URectLightComponent* A, const URectLightComponent* B) { return DistSq(A) < DistSq(B); });
		}
		Candidates.SetNum(Keep);
	}

	for (const TWeakObjectPtr<URectLightComponent>& Weak : ShadowedLights)
	{
		URectLightComponent* L = Weak.Get();
		if (L && !Candidates.Contains(L)) L->SetCastShadows(false);
	}
	ShadowedLights.Reset();
	for (URectLightComponent* L : Candidates)
	{
		if (!L->CastShadows) L->SetCastShadows(true);
		ShadowedLights.Add(L);
	}
}

void ABRLevel0WorldManager::ApplyUserPrefs()
{
	APostProcessVolume* Ppv = OwnedPostProcess.Get();
	if (!Ppv)
	{
		return;
	}
	const FBRUserPrefs& Prefs = FBRUserPrefs::Get();
	FPostProcessSettings& S = Ppv->Settings;
	S.bOverride_AutoExposureBias = true;
	S.AutoExposureBias = FMath::Clamp(Prefs.BrightnessEV, -2.f, 2.f);
	S.bOverride_FilmGrainIntensity = true;
	S.FilmGrainIntensity = Prefs.FilmGrainIntensity();
	S.bOverride_MotionBlurAmount = true;
	S.MotionBlurAmount = Prefs.bMotionBlur ? 0.35f : 0.f;
	NextShadowUpdateTime = 0.0; // lamp-shadow budget may have changed: re-rank next tick
}

void ABRLevel0WorldManager::EndPlay(const EEndPlayReason::Type Reason)
{
	FBRUserPrefs::OnChanged().Remove(PrefsChangedHandle);
	for (const TPair<FIntPoint, TObjectPtr<ABRLevel0ChunkActor>>& Pair : Chunks)
	{
		if (Pair.Value) Pair.Value->Destroy();
	}
	Chunks.Reset();
	Super::EndPlay(Reason);
}

void ABRLevel0WorldManager::EnsurePostProcess()
{
	if (GetNetMode() == NM_DedicatedServer)
	{
		return;
	}
	for (TActorIterator<APostProcessVolume> It(GetWorld()); It; ++It)
	{
		if (It->bUnbound)
		{
			return; // the map provides its own global post process
		}
	}
	FActorSpawnParameters Params;
	Params.Owner = this;
	APostProcessVolume* Ppv = GetWorld()->SpawnActor<APostProcessVolume>(Params);
	if (!Ppv)
	{
		return;
	}
	Ppv->bUnbound = true;
	FPostProcessSettings& S = Ppv->Settings;
	// Physically based exposure for an evenly lit office interior (~300-500 lux): EV100 roughly 7-9.
	S.bOverride_AutoExposureMethod = true;
	S.AutoExposureMethod = AEM_Histogram;
	S.bOverride_AutoExposureMinBrightness = true;
	S.AutoExposureMinBrightness = 5.0f;
	S.bOverride_AutoExposureMaxBrightness = true;
	S.AutoExposureMaxBrightness = 10.0f;
	S.bOverride_AutoExposureSpeedUp = true;
	S.AutoExposureSpeedUp = 1.5f;
	S.bOverride_AutoExposureSpeedDown = true;
	S.AutoExposureSpeedDown = 2.5f;
	// Restrained lens effects: no VHS filter, no heavy grain or blur hiding geometry.
	S.bOverride_BloomIntensity = true;
	S.BloomIntensity = 0.35f;
	S.bOverride_VignetteIntensity = true;
	S.VignetteIntensity = 0.25f;
	S.bOverride_FilmGrainIntensity = true;
	S.FilmGrainIntensity = 0.0f;
	S.bOverride_MotionBlurAmount = true;
	S.MotionBlurAmount = 0.0f;
	OwnedPostProcess = Ppv;
	ApplyUserPrefs(); // brightness, grain and motion blur follow the player's settings
}
