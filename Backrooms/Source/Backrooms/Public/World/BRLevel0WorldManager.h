#pragma once

#include "CoreMinimal.h"
#include "GameFramework/Actor.h"

// Pure STL headers; full types are required for TUniquePtr members of a UCLASS.
#include "BackroomsCore/ChunkStreaming.h"
#include "BackroomsCore/Level0Layout.h"

#include "BRLevel0WorldManager.generated.h"

class ABRLevel0ChunkActor;
class ABRGameState;
class UBRLevel0Kit;
class APostProcessVolume;
class URectLightComponent;

/**
 * Streams the effectively endless Level 0 around all observers on THIS machine.
 * Exists locally on the server and on every client (spawned by ABRGameState, not replicated).
 * Only the world seed is replicated; geometry is regenerated deterministically everywhere.
 */
UCLASS(NotPlaceable)
class BACKROOMS_API ABRLevel0WorldManager : public AActor
{
	GENERATED_BODY()

public:
	ABRLevel0WorldManager();
	virtual ~ABRLevel0WorldManager() override;

	/**
	 * Returns this machine's manager, spawning it if needed. Called by the GameMode (players can be restarted
	 * before world BeginPlay on a listen server) and by the GameState on clients.
	 */
	static ABRLevel0WorldManager* FindOrSpawn(UWorld* World);

	virtual void BeginPlay() override;
	virtual void Tick(float DeltaSeconds) override;
	virtual void EndPlay(const EEndPlayReason::Type Reason) override;

	/** Chunk-space coordinate of a world location. */
	FIntPoint WorldToChunk(const FVector& Location) const;
	/** World location of a cell centre, at floor height. */
	FVector CellCenterToWorld(int64 CellX, int64 CellY) const;

	/** Synchronously builds all chunks within Radius of Location (spawn safety: floor exists before the pawn lands). */
	void EnsureChunksAround(const FVector& Location, int32 Radius);

	bool IsInitialized() const { return Generator.IsValid(); }
	/** Initialises from the GameState seed if possible. */
	bool EnsureInitialized() { return Generator.IsValid() || TryInitialize(); }

	/** Visual kit. If empty, DefaultKitPath is loaded; if that does not exist either, engine cubes are used. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Level0")
	TObjectPtr<UBRLevel0Kit> Kit;

	/** Created by Tools/Unreal/setup_level0_assets.py. Cooked via DirectoriesToAlwaysCook (DefaultGame.ini). */
	static constexpr const TCHAR* DefaultKitPath = TEXT("/Game/Level0/DA_Level0Kit.DA_Level0Kit");

	/** Chunks (16 x 1.22 m = 19.5 m) kept around each observer. Radius 3 = 7x7 chunks = ~136 m square. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Level0|Streaming", meta = (ClampMin = "1", ClampMax = "8"))
	int32 LoadRadius = 3;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Level0|Streaming", meta = (ClampMin = "1", ClampMax = "10"))
	int32 UnloadRadius = 4;

	/** Chunks within this radius of a LOCAL viewer get real rect lights; farther chunks rely on emissive lenses + Lumen. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Level0|Lighting", meta = (ClampMin = "0", ClampMax = "4"))
	int32 LightRadius = 1;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Level0|Streaming", meta = (ClampMin = "1"))
	int32 MaxChunkBuildsPerFrame = 1;

private:
	bool TryInitialize();
	void GatherObservers(std::vector<br::FChunkCoord>& OutAll, TArray<FIntPoint>& OutLocalViewers, TArray<FVector>& OutLocalViewPoints) const;
	/** Gives the N fixtures nearest to a local viewer real shadows; all others stay shadowless (cost control). */
	void UpdateShadowBudget(const TArray<FVector>& LocalViewPoints);
	/** Applies FBRUserPrefs to the post-process volume this manager owns. */
	void ApplyUserPrefs();
	void SpawnChunk(const br::FChunkCoord& Coord);
	void DestroyChunk(const br::FChunkCoord& Coord);
	void EnsurePostProcess();

	TUniquePtr<br::FLevel0Generator> Generator;
	TUniquePtr<br::FChunkStreamer> Streamer;

	UPROPERTY(Transient)
	TMap<FIntPoint, TObjectPtr<ABRLevel0ChunkActor>> Chunks;

	int64 ActiveSeed = 0;

	/** Only set when this manager spawned the global volume; a map-authored volume is never modified. */
	TWeakObjectPtr<APostProcessVolume> OwnedPostProcess;
	TArray<TWeakObjectPtr<URectLightComponent>> ShadowedLights;
	double NextShadowUpdateTime = 0.0;
	FDelegateHandle PrefsChangedHandle;
};
