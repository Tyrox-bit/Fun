#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"
#include "BackroomsCore/Level0Layout.h"
#include "BRLevel0ChunkActor.generated.h"

class UBRLevel0Kit;
class UInstancedStaticMeshComponent;
class URectLightComponent;
struct FBRKitPiece;

/**
 * Visual + collision representation of one generated Level 0 chunk.
 * Spawned locally on every machine (server and clients) from the replicated world seed; never replicated
 * itself. Deterministic generation guarantees that every machine builds identical geometry.
 */
UCLASS(NotPlaceable, Transient)
class BACKROOMS_API ABRLevel0ChunkActor : public AActor
{
	GENERATED_BODY()

public:
	ABRLevel0ChunkActor();

	void Build(const br::FLevel0Chunk& Chunk, const br::FLevel0Params& Params, const UBRLevel0Kit* Kit);

	/** Rect lights are only active near observers (performance). Emissive lenses stay visible everywhere. */
	void SetLightsActive(bool bActive);
	bool AreLightsActive() const { return bLightsActive; }

	/**
	 * Drives flickering tubes from a shared clock (server world time) so all players see the same flicker.
	 * bSteady (accessibility "Reduce flicker"): faulty tubes stay on at their dimmed output instead of strobing.
	 */
	void UpdateFlicker(double SharedTimeSeconds, bool bSteady);

	/** Appends the rect lights that are currently switched on (for shadow budgeting). */
	void GetActiveLights(TArray<URectLightComponent*>& Out) const;

	FIntPoint GetChunkCoord() const { return ChunkCoord; }
	uint64 GetFingerprint() const { return Fingerprint; }

private:
	UInstancedStaticMeshComponent* MakeIsm(const TCHAR* Name, const FBRKitPiece& Piece, bool bCollision);
	static FTransform FitBox(const FBRKitPiece& Piece, const FVector& Min, const FVector& Max, bool bRotate90 = false);
	/** Chunk-local rigid transform that tips a ceiling panel at (X0, Y0) up about its pivot edge. */
	static FTransform DisplacedPanelOffset(const br::FCeilingPanelPose& Pose, double X0, double Y0, double Height);

	UPROPERTY()
	TObjectPtr<USceneComponent> Root;

	UPROPERTY()
	TArray<TObjectPtr<URectLightComponent>> Lights;

	TArray<uint32> LightFlickerSeeds; // 0 = steady light

	/** Diffusers of flickering fixtures: per-instance custom data 0 scales their emissive (kit material). */
	UPROPERTY()
	TObjectPtr<UInstancedStaticMeshComponent> FlickerLensIsm;
	TArray<int32> LightToFlickerLens; // INDEX_NONE for steady fixtures

	FIntPoint ChunkCoord = FIntPoint::ZeroValue;
	uint64 Fingerprint = 0;
	bool bLightsActive = false;
};
