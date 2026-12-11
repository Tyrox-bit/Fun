#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "BRLevel0Kit.generated.h"

class UStaticMesh;
class UMaterialInterface;

/**
 * One modular piece. The chunk builder places every piece by fitting its native bounds into a target box,
 * so the same code works for authored kit meshes (exact size, scale 1) and for the engine cube fallback.
 */
USTRUCT(BlueprintType)
struct FBRKitPiece
{
	GENERATED_BODY()

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Kit")
	TObjectPtr<UStaticMesh> Mesh = nullptr;

	/** Size of the mesh as authored, in cm (X length, Y width, Z height). */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Kit")
	FVector NativeSize = FVector(100.0);

	/** true: pivot at the bounds centre (engine cube). false: pivot at the min corner (kit convention). */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Kit")
	bool bPivotAtCenter = false;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Kit")
	TObjectPtr<UMaterialInterface> Material = nullptr;
};

/** Visual kit and lighting parameters for Level 0. Created by Tools/Unreal/setup_level0_assets.py. */
UCLASS(BlueprintType)
class BACKROOMS_API UBRLevel0Kit : public UDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece Wall;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece CornerPost;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece Pillar;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece Floor;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece CeilingTile;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece CeilingGridBar;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece TrofferLens;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece TrofferLensFlicker;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece TrofferLensDead;
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Pieces") FBRKitPiece Plenum;

	/** Luminous flux per 2x4 ft fluorescent troffer. Typical 3-lamp T8 fixtures emit roughly 4000-6000 lm. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Lighting", meta = (ClampMin = "0"))
	float TrofferLumens = 4200.f;

	/** Cool-white fluorescent tubes are typically 3500-4100 K. */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Lighting", meta = (ClampMin = "1700", ClampMax = "12000"))
	float TrofferTemperatureK = 4100.f;

	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Lighting", meta = (ClampMin = "50"))
	float TrofferAttenuationRadius = 650.f;

	/**
	 * Every fixture casts shadows (MegaLights builds only). When false, the player's "Lamp shadows" setting decides
	 * how many of the nearest fixtures cast shadows.
	 */
	UPROPERTY(EditAnywhere, BlueprintReadOnly, Category = "Lighting")
	bool bTroffersCastShadows = false;
};
