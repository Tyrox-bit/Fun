#include "World/BRLevel0ChunkActor.h"

#include "Components/InstancedStaticMeshComponent.h"
#include "Components/RectLightComponent.h"
#include "Engine/CollisionProfile.h"
#include "Engine/StaticMesh.h"
#include "Materials/MaterialInstanceDynamic.h"
#include "World/BRLevel0Kit.h"

#include "BackroomsCore/Hash.h"

namespace
{
	// Real-world constants of the modular kit (cm).
	constexpr double TileCm = 60.96;     // 2 ft ceiling tile
	constexpr double PillarCm = 42.0;
	constexpr double PostExtraCm = 0.4;  // corner posts sit 2 mm proud of the wall faces: no coplanar z-fighting
	constexpr double GridBarWidthCm = 2.4;
	constexpr double GridBarDepthCm = 1.2;
	constexpr double FloorThicknessCm = 4.0;
	constexpr double PlenumGapCm = 45.0;

	// Linear colours for the no-asset fallback (engine BasicShapeMaterial "Color" parameter).
	const FLinearColor FallbackWall(0.60f, 0.47f, 0.16f);
	const FLinearColor FallbackCarpet(0.30f, 0.22f, 0.09f);
	const FLinearColor FallbackCeiling(0.68f, 0.64f, 0.52f);
	const FLinearColor FallbackMetal(0.60f, 0.60f, 0.56f);
	const FLinearColor FallbackLens(1.0f, 1.0f, 0.95f);
	const FLinearColor FallbackDark(0.02f, 0.02f, 0.02f);
}

ABRLevel0ChunkActor::ABRLevel0ChunkActor()
{
	PrimaryActorTick.bCanEverTick = false;
	bReplicates = false;
	SetCanBeDamaged(false);

	Root = CreateDefaultSubobject<USceneComponent>(TEXT("Root"));
	Root->SetMobility(EComponentMobility::Static);
	SetRootComponent(Root);
}

FTransform ABRLevel0ChunkActor::FitBox(const FBRKitPiece& Piece, const FVector& Min, const FVector& Max, bool bRotate90)
{
	const FVector Size = Max - Min;
	// With a 90 degree yaw the mesh's X axis runs along world Y.
	const FVector Target = bRotate90 ? FVector(Size.Y, Size.X, Size.Z) : Size;
	const FVector Native(FMath::Max(Piece.NativeSize.X, 0.01), FMath::Max(Piece.NativeSize.Y, 0.01), FMath::Max(Piece.NativeSize.Z, 0.01));
	const FVector Scale = Target / Native;
	const FRotator Rotation(0.0, bRotate90 ? 90.0 : 0.0, 0.0);

	FVector Location;
	if (Piece.bPivotAtCenter)
	{
		Location = (Min + Max) * 0.5;
	}
	else if (bRotate90)
	{
		// Yaw +90: local +X -> world +Y, local +Y -> world -X. The min-corner pivot lands at (Max.X, Min.Y).
		Location = FVector(Max.X, Min.Y, Min.Z);
	}
	else
	{
		Location = Min;
	}
	return FTransform(Rotation, Location, Scale);
}

FTransform ABRLevel0ChunkActor::DisplacedPanelOffset(const br::FCeilingPanelPose& Pose, double X0, double Y0, double Height)
{
	// The panel stays on the grid along its pivot edge and is tipped up about that edge. Rotating the vector
	// from the pivot into the panel by the angle below lifts the far edge by RaiseMm.
	const double Angle = FMath::Asin(FMath::Clamp(Pose.RaiseMm / 10.0 / TileCm, 0.0, 0.5));
	FVector Pivot;
	FQuat Rotation;
	switch (Pose.PivotEdge)
	{
	case br::FCeilingPanelPose::West:  Pivot = FVector(X0, Y0, Height);          Rotation = FQuat(FVector::YAxisVector, -Angle); break;
	case br::FCeilingPanelPose::East:  Pivot = FVector(X0 + TileCm, Y0, Height); Rotation = FQuat(FVector::YAxisVector, Angle); break;
	case br::FCeilingPanelPose::South: Pivot = FVector(X0, Y0, Height);          Rotation = FQuat(FVector::XAxisVector, Angle); break;
	default:                           Pivot = FVector(X0, Y0 + TileCm, Height); Rotation = FQuat(FVector::XAxisVector, -Angle); break;
	}
	// Applied after the panel's own transform: move the pivot to the origin, rotate, move back.
	return FTransform(-Pivot) * FTransform(Rotation) * FTransform(Pivot);
}

UInstancedStaticMeshComponent* ABRLevel0ChunkActor::MakeIsm(const TCHAR* Name, const FBRKitPiece& Piece, bool bCollision)
{
	UInstancedStaticMeshComponent* Ism = NewObject<UInstancedStaticMeshComponent>(this, Name);
	Ism->SetMobility(EComponentMobility::Static);
	Ism->SetupAttachment(Root);
	Ism->SetStaticMesh(Piece.Mesh);
	if (Piece.Material)
	{
		Ism->SetMaterial(0, Piece.Material);
	}
	Ism->SetCollisionProfileName(bCollision ? UCollisionProfile::BlockAll_ProfileName : UCollisionProfile::NoCollision_ProfileName);
	Ism->SetCanEverAffectNavigation(bCollision);
	Ism->RegisterComponent();
	AddInstanceComponent(Ism);
	return Ism;
}

void ABRLevel0ChunkActor::Build(const br::FLevel0Chunk& Chunk, const br::FLevel0Params& Params, const UBRLevel0Kit* Kit)
{
	ChunkCoord = FIntPoint(static_cast<int32>(Chunk.ChunkX), static_cast<int32>(Chunk.ChunkY));
	Fingerprint = Chunk.Fingerprint();

	const double Cell = Params.CellSizeMm / 10.0;
	const double Height = Params.CeilingHeightMm / 10.0;
	const double Thick = Params.WallThicknessMm / 10.0;
	const int32 N = Chunk.N;
	const double Extent = N * Cell;
	const int64 OriginX = Chunk.OriginCellX();
	const int64 OriginY = Chunk.OriginCellY();
	auto LocalX = [&](int64 GlobalCell) { return static_cast<double>(GlobalCell - OriginX) * Cell; };
	auto LocalY = [&](int64 GlobalCell) { return static_cast<double>(GlobalCell - OriginY) * Cell; };

	// Resolve kit pieces, falling back to the engine cube with flat colours if no kit is assigned yet.
	UStaticMesh* Cube = LoadObject<UStaticMesh>(nullptr, TEXT("/Engine/BasicShapes/Cube.Cube"));
	UMaterialInterface* BasicMat = LoadObject<UMaterialInterface>(nullptr, TEXT("/Engine/BasicShapes/BasicShapeMaterial.BasicShapeMaterial"));
	auto Resolve = [&](const FBRKitPiece* Source, const FLinearColor& Color) -> FBRKitPiece
	{
		if (Source && Source->Mesh)
		{
			return *Source;
		}
		FBRKitPiece P;
		P.Mesh = Cube;
		P.NativeSize = FVector(100.0);
		P.bPivotAtCenter = true;
		if (BasicMat)
		{
			UMaterialInstanceDynamic* Mid = UMaterialInstanceDynamic::Create(BasicMat, this);
			Mid->SetVectorParameterValue(TEXT("Color"), Color);
			P.Material = Mid;
		}
		return P;
	};
	const FBRKitPiece WallP = Resolve(Kit ? &Kit->Wall : nullptr, FallbackWall);
	const FBRKitPiece PostP = Resolve(Kit ? &Kit->CornerPost : nullptr, FallbackWall);
	const FBRKitPiece PillarP = Resolve(Kit ? &Kit->Pillar : nullptr, FallbackWall);
	const FBRKitPiece FloorP = Resolve(Kit ? &Kit->Floor : nullptr, FallbackCarpet);
	const FBRKitPiece TileP = Resolve(Kit ? &Kit->CeilingTile : nullptr, FallbackCeiling);
	const FBRKitPiece BarP = Resolve(Kit ? &Kit->CeilingGridBar : nullptr, FallbackMetal);
	const FBRKitPiece LensP = Resolve(Kit ? &Kit->TrofferLens : nullptr, FallbackLens);
	const FBRKitPiece LensFlickerP = Resolve(Kit ? &Kit->TrofferLensFlicker : nullptr, FallbackLens);
	const FBRKitPiece LensDeadP = Resolve(Kit ? &Kit->TrofferLensDead : nullptr, FallbackMetal);
	const FBRKitPiece PlenumP = Resolve(Kit ? &Kit->Plenum : nullptr, FallbackDark);

	// --- Walls, corner posts, pillars
	TArray<FTransform> WallT, PostT, PillarT;
	for (const br::FWallSegment& S : Chunk.Walls)
	{
		for (int32 I = 0; I < S.Length; ++I)
		{
			if (S.bAlongX)
			{
				const double X0 = LocalX(S.X + I), Y = LocalY(S.Y);
				WallT.Add(FitBox(WallP, FVector(X0, Y - Thick / 2, 0), FVector(X0 + Cell, Y + Thick / 2, Height)));
			}
			else
			{
				const double X = LocalX(S.X), Y0 = LocalY(S.Y + I);
				WallT.Add(FitBox(WallP, FVector(X - Thick / 2, Y0, 0), FVector(X + Thick / 2, Y0 + Cell, Height), true));
			}
		}
	}
	const double PostHalf = (Thick + PostExtraCm) / 2;
	for (const auto& [Px, Py] : Chunk.CornerPosts)
	{
		const FVector C(LocalX(Px), LocalY(Py), 0);
		PostT.Add(FitBox(PostP, C - FVector(PostHalf, PostHalf, 0), C + FVector(PostHalf, PostHalf, Height)));
	}
	for (const auto& [Px, Py] : Chunk.Pillars)
	{
		const FVector C(LocalX(Px), LocalY(Py), 0);
		PillarT.Add(FitBox(PillarP, C - FVector(PillarCm / 2, PillarCm / 2, 0), C + FVector(PillarCm / 2, PillarCm / 2, Height)));
	}
	MakeIsm(TEXT("Walls"), WallP, true)->AddInstances(WallT, false);
	MakeIsm(TEXT("CornerPosts"), PostP, true)->AddInstances(PostT, false);
	MakeIsm(TEXT("Pillars"), PillarP, true)->AddInstances(PillarT, false);

	// --- Floor and plenum: one slab each (materials are world-aligned, so scaling does not stretch textures)
	MakeIsm(TEXT("Floor"), FloorP, true)->AddInstance(FitBox(FloorP, FVector(0, 0, -FloorThicknessCm), FVector(Extent, Extent, 0)));
	MakeIsm(TEXT("Plenum"), PlenumP, false)->AddInstance(FitBox(PlenumP, FVector(0, 0, Height + PlenumGapCm), FVector(Extent, Extent, Height + PlenumGapCm + 2)));

	// --- Ceiling tiles (2x2 per cell; troffers occupy the west tile column), stains as per-instance custom data
	UInstancedStaticMeshComponent* TileIsm = MakeIsm(TEXT("CeilingTiles"), TileP, false);
	TileIsm->SetNumCustomDataFloats(1);
	UInstancedStaticMeshComponent* LensIsm = MakeIsm(TEXT("TrofferLenses"), LensP, false);
	UInstancedStaticMeshComponent* LensFlickerIsm = MakeIsm(TEXT("TrofferLensesFlicker"), LensFlickerP, false);
	UInstancedStaticMeshComponent* LensDeadIsm = MakeIsm(TEXT("TrofferLensesDead"), LensDeadP, false);
	LensIsm->SetCastShadow(false);
	LensFlickerIsm->SetCastShadow(false);
	LensFlickerIsm->SetNumCustomDataFloats(1);
	FlickerLensIsm = LensFlickerIsm;
	LightToFlickerLens.Reset();

	Lights.Reset();
	LightFlickerSeeds.Reset();
	for (int32 Ly = 0; Ly < N; ++Ly)
	{
		for (int32 Lx = 0; Lx < N; ++Lx)
		{
			const br::ECeilingTile Type = Chunk.Ceiling[Ly * N + Lx];
			const bool bTroffer = br::IsLightTile(Type);
			const uint64 CellHash = br::HashValues(Chunk.Seed, Lx, Ly);
			for (int32 Tx = 0; Tx < 2; ++Tx)
			{
				for (int32 Ty = 0; Ty < 2; ++Ty)
				{
					// Panel decisions come from the core, so the look-dev renderer builds the same ceiling.
					const br::ECeilingPanel Panel = Chunk.Panel(Lx, Ly, Tx, Ty);
					if (Panel == br::ECeilingPanel::Troffer || Panel == br::ECeilingPanel::Missing) continue;
					const double X0 = Lx * Cell + Tx * TileCm, Y0 = Ly * Cell + Ty * TileCm;
					FTransform T = FitBox(TileP, FVector(X0, Y0, Height), FVector(X0 + TileCm, Y0 + TileCm, Height + 1.5));
					if (Panel == br::ECeilingPanel::Displaced)
					{
						T = T * DisplacedPanelOffset(Chunk.DisplacedPanelPose(Lx, Ly), X0, Y0, Height);
					}
					const int32 Index = TileIsm->AddInstance(T);
					TileIsm->SetCustomDataValue(Index, 0, Panel == br::ECeilingPanel::Stained ? 1.f : 0.f, false);
				}
			}
			if (!bTroffer) continue;

			const double X0 = Lx * Cell, Y0 = Ly * Cell;
			const FVector LensMin(X0 + 2, Y0 + 2, Height - 1.0);
			const FVector LensMax(X0 + TileCm - 2, Y0 + Cell - 2, Height - 0.5);
			UInstancedStaticMeshComponent* Target = Type == br::ECeilingTile::Light ? LensIsm : (Type == br::ECeilingTile::LightFlicker ? LensFlickerIsm : LensDeadIsm);
			const FBRKitPiece& LensPiece = Type == br::ECeilingTile::LightDead ? LensDeadP : (Type == br::ECeilingTile::LightFlicker ? LensFlickerP : LensP);
			const int32 LensIndex = Target->AddInstance(FitBox(LensPiece, LensMin, LensMax));
			if (Type == br::ECeilingTile::LightDead) continue;
			if (Type == br::ECeilingTile::LightFlicker)
			{
				LensFlickerIsm->SetCustomDataValue(LensIndex, 0, 1.f, false);
			}

			URectLightComponent* Light = NewObject<URectLightComponent>(this);
			Light->SetMobility(EComponentMobility::Movable);
			Light->SetupAttachment(Root);
			Light->SetRelativeLocation(FVector(X0 + TileCm / 2, Y0 + Cell / 2, Height - 2.0));
			Light->SetRelativeRotation(FRotator(-90.0, 0.0, 0.0)); // rect lights emit along local +X: point it down
			Light->SourceWidth = static_cast<float>(Cell - 6.0);   // local Y -> world Y (long side)
			Light->SourceHeight = static_cast<float>(TileCm - 6.0); // local Z -> world X
			Light->IntensityUnits = ELightUnits::Lumens;
			const float Lumens = Kit ? Kit->TrofferLumens : 4200.f;
			Light->Intensity = Type == br::ECeilingTile::LightFlicker ? Lumens * 0.6f : Lumens;
			Light->bUseTemperature = true;
			Light->Temperature = Kit ? Kit->TrofferTemperatureK : 4100.f;
			Light->AttenuationRadius = Kit ? Kit->TrofferAttenuationRadius : 650.f;
			Light->SetCastShadows(Kit && Kit->bTroffersCastShadows); // otherwise budgeted by the world manager
			Light->SetVisibility(false);
			Light->RegisterComponent();
			AddInstanceComponent(Light);
			Lights.Add(Light);
			LightFlickerSeeds.Add(Type == br::ECeilingTile::LightFlicker ? static_cast<uint32>(CellHash | 1u) : 0u);
			LightToFlickerLens.Add(Type == br::ECeilingTile::LightFlicker ? LensIndex : INDEX_NONE);
		}
	}
	TileIsm->MarkRenderStateDirty();
	LensFlickerIsm->MarkRenderStateDirty();

	// --- Suspended-ceiling T-bar grid: this chunk owns the lines on its west/south edges and inside it.
	TArray<FTransform> BarT;
	const int32 TilesPerSide = FMath::RoundToInt32(Extent / TileCm);
	for (int32 K = 0; K < TilesPerSide; ++K)
	{
		const double P = K * TileCm;
		BarT.Add(FitBox(BarP, FVector(P - GridBarWidthCm / 2, 0, Height - GridBarDepthCm), FVector(P + GridBarWidthCm / 2, Extent, Height)));
		BarT.Add(FitBox(BarP, FVector(0, P - GridBarWidthCm / 2, Height - GridBarDepthCm), FVector(Extent, P + GridBarWidthCm / 2, Height)));
	}
	MakeIsm(TEXT("CeilingGrid"), BarP, false)->AddInstances(BarT, false);
}

void ABRLevel0ChunkActor::SetLightsActive(bool bActive)
{
	if (bActive == bLightsActive) return;
	bLightsActive = bActive;
	for (URectLightComponent* Light : Lights)
	{
		if (Light) Light->SetVisibility(bActive);
	}
	if (!bActive && FlickerLensIsm)
	{
		// Far away the tubes are only emissive: leave them lit rather than frozen mid-flicker.
		for (const int32 LensIndex : LightToFlickerLens)
		{
			if (LensIndex != INDEX_NONE) FlickerLensIsm->SetCustomDataValue(LensIndex, 0, 1.f, false);
		}
		FlickerLensIsm->MarkRenderStateDirty();
	}
}

void ABRLevel0ChunkActor::UpdateFlicker(double SharedTimeSeconds, bool bSteady)
{
	if (!bLightsActive) return;
	// 12 Hz decision rate: ballast stutter, not strobe. Deterministic from seed + shared clock.
	const int64 Step = static_cast<int64>(SharedTimeSeconds * 12.0);
	for (int32 I = 0; I < Lights.Num(); ++I)
	{
		if (LightFlickerSeeds[I] == 0 || !Lights[I]) continue;
		const bool bOn = bSteady || (br::HashValues(LightFlickerSeeds[I], Step) % 100u) > 28u;
		if (Lights[I]->IsVisible() != bOn)
		{
			Lights[I]->SetVisibility(bOn);
			// The diffuser follows its tube; a faint afterglow reads as a real fluorescent dropping out.
			const int32 LensIndex = LightToFlickerLens.IsValidIndex(I) ? LightToFlickerLens[I] : INDEX_NONE;
			if (FlickerLensIsm && LensIndex != INDEX_NONE)
			{
				FlickerLensIsm->SetCustomDataValue(LensIndex, 0, bOn ? 1.f : 0.06f, true);
			}
		}
	}
}

void ABRLevel0ChunkActor::GetActiveLights(TArray<URectLightComponent*>& Out) const
{
	if (!bLightsActive) return;
	for (URectLightComponent* Light : Lights)
	{
		if (Light) Out.Add(Light);
	}
}
