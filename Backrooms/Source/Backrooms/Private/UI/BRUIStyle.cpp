#include "UI/BRUIStyle.h"

#include "Brushes/SlateColorBrush.h"
#include "Brushes/SlateNoResource.h"
#include "Brushes/SlateRoundedBoxBrush.h"
#include "Core/BRLog.h"
#include "Fonts/CompositeFont.h"
#include "Engine/Texture2D.h"
#include "Misc/Paths.h"
#include "TextureResource.h"

#include <initializer_list>

namespace
{
	struct FStyleData
	{
		FSlateFontInfo BaseFonts[static_cast<int32>(EBRFont::Count)];
		TUniquePtr<FSlateBrush> Solid;
		TUniquePtr<FSlateBrush> None;
		TUniquePtr<FSlateBrush> KeyCap;
		TUniquePtr<FSlateBrush> Outline;
		TUniquePtr<FSlateBrush> OutlineRule;
		TUniquePtr<FSlateBrush> OutlineAccent;
		TUniquePtr<FSlateBrush> Dot;
		TUniquePtr<FSlateBrush> ScrimLeft;
		TUniquePtr<FSlateBrush> ScrimBottom;
		TUniquePtr<FSlateBrush> Plate;
		TUniquePtr<FSlateBrush> FadeRight;
		TArray<TObjectPtr<UTexture2D>> Textures; // rooted while the style lives
	};

	TUniquePtr<FStyleData> GStyle;

	FLinearColor FromSrgb(uint8 R, uint8 G, uint8 B, float Alpha)
	{
		FLinearColor C(FColor(R, G, B, 255)); // FColor -> FLinearColor converts sRGB to linear
		C.A = Alpha;
		return C;
	}

	const TCHAR* FontFile(EBRFont Face)
	{
		switch (Face)
		{
		case EBRFont::SansLight:    return TEXT("IBMPlexSans-Light.ttf");
		case EBRFont::Sans:         return TEXT("IBMPlexSans-Regular.ttf");
		case EBRFont::SansMedium:   return TEXT("IBMPlexSans-Medium.ttf");
		case EBRFont::SansSemiBold: return TEXT("IBMPlexSans-SemiBold.ttf");
		case EBRFont::CondMedium:   return TEXT("IBMPlexSansCondensed-Medium.ttf");
		case EBRFont::CondSemiBold: return TEXT("IBMPlexSansCondensed-SemiBold.ttf");
		case EBRFont::Mono:         return TEXT("IBMPlexMono-Regular.ttf");
		case EBRFont::MonoMedium:   return TEXT("IBMPlexMono-Medium.ttf");
		default:                    return TEXT("IBMPlexSans-Regular.ttf");
		}
	}

	/** Small sRGB+alpha texture filled by Fn(x, y) -> FColor. Clamped, bilinear, never streamed. */
	UTexture2D* MakeTexture(int32 W, int32 H, TFunctionRef<FColor(int32, int32)> Fn)
	{
		UTexture2D* Tex = UTexture2D::CreateTransient(W, H, PF_B8G8R8A8);
		if (!Tex)
		{
			return nullptr;
		}
		Tex->SRGB = true;
		Tex->Filter = TF_Bilinear;
		Tex->AddressX = TA_Clamp;
		Tex->AddressY = TA_Clamp;
		Tex->NeverStream = true;
		Tex->LODGroup = TEXTUREGROUP_UI;

		FTexture2DMipMap& Mip = Tex->GetPlatformData()->Mips[0];
		FColor* Pixels = static_cast<FColor*>(Mip.BulkData.Lock(LOCK_READ_WRITE));
		for (int32 Y = 0; Y < H; ++Y)
		{
			for (int32 X = 0; X < W; ++X)
			{
				Pixels[Y * W + X] = Fn(X, Y);
			}
		}
		Mip.BulkData.Unlock();
		Tex->UpdateResource();
		Tex->AddToRoot();
		return Tex;
	}

	TUniquePtr<FSlateBrush> ImageBrush(UTexture2D* Tex, const FVector2D& Size)
	{
		TUniquePtr<FSlateBrush> B = MakeUnique<FSlateBrush>();
		B->DrawAs = ESlateBrushDrawType::Image;
		B->Tiling = ESlateBrushTileType::NoTile;
		B->ImageSize = Size;
		if (Tex)
		{
			B->SetResourceObject(Tex);
		}
		return B;
	}

	uint8 ToByte(float V) { return static_cast<uint8>(FMath::Clamp(FMath::RoundToInt(V * 255.f), 0, 255)); }

	struct FStop
	{
		float Pos;
		float Alpha;
	};

	/** Piecewise-linear alpha ramp through stops with ascending Pos in [0,1] (CSS linear-gradient). */
	float Ramp(float T, std::initializer_list<FStop> Stops)
	{
		const FStop* Prev = nullptr;
		for (const FStop& S : Stops)
		{
			if (T <= S.Pos)
			{
				if (!Prev)
				{
					return S.Alpha;
				}
				const float U = (T - Prev->Pos) / FMath::Max(S.Pos - Prev->Pos, KINDA_SMALL_NUMBER);
				return FMath::Lerp(Prev->Alpha, S.Alpha, U);
			}
			Prev = &S;
		}
		return Prev ? Prev->Alpha : 0.f;
	}
}

void FBRUIStyle::Initialize()
{
	if (GStyle)
	{
		return;
	}
	GStyle = MakeUnique<FStyleData>();
	FStyleData& S = *GStyle;

	const FString FontDir = FPaths::Combine(FPaths::ProjectContentDir(), TEXT("UI"), TEXT("Fonts"));
	for (int32 I = 0; I < static_cast<int32>(EBRFont::Count); ++I)
	{
		const FString Path = FPaths::Combine(FontDir, FontFile(static_cast<EBRFont>(I)));
		if (!FPaths::FileExists(Path))
		{
			UE_LOG(LogBackrooms, Warning, TEXT("UI font missing: %s (falling back to the engine font)"), *Path);
		}
		// One composite font per face; Font() copies it and only changes size/tracking, so the
		// Slate font cache sees a handful of faces instead of one per call. (The FString path constructor of
		// FSlateFontInfo is deprecated since 5.9 and built the same standalone composite internally.)
		const TSharedPtr<const FCompositeFont> Face =
			MakeShared<FStandaloneCompositeFont>(TEXT("Regular"), Path, EFontHinting::Auto, EFontLoadingPolicy::LazyLoad);
		S.BaseFonts[I] = FSlateFontInfo(Face, 12.f);
	}

	S.Solid = MakeUnique<FSlateColorBrush>(FLinearColor::White);
	S.None = MakeUnique<FSlateNoResource>();
	S.KeyCap = MakeUnique<FSlateRoundedBoxBrush>(FLinearColor::Transparent, 3.f, Paper4(), 1.f);
	S.Outline = MakeUnique<FSlateRoundedBoxBrush>(FLinearColor::Transparent, 0.f, Paper4(), 1.f);
	S.OutlineRule = MakeUnique<FSlateRoundedBoxBrush>(FLinearColor::Transparent, 0.f, Rule(), 1.f);
	S.OutlineAccent = MakeUnique<FSlateRoundedBoxBrush>(FLinearColor::Transparent, 0.f, Accent(0.22f), 1.f);
	S.Dot = MakeUnique<FSlateRoundedBoxBrush>(FLinearColor::White, 64.f);

	// Shade colour #080807 (rgb 8,8,7); gradients are authored as alpha ramps, exactly as in the mockup CSS.
	auto Shade = [](float Alpha) { return FColor(8, 8, 7, ToByte(Alpha)); };

	UTexture2D* Left = MakeTexture(256, 1, [&](int32 X, int32) {
		const float T = (X + 0.5f) / 256.f;
		return Shade(Ramp(T, { {0.f, 0.92f}, {0.26f, 0.78f}, {0.52f, 0.30f}, {0.72f, 0.05f}, {1.f, 0.f} }));
	});
	UTexture2D* Bottom = MakeTexture(1, 256, [&](int32, int32 Y) {
		const float T = 1.f - (Y + 0.5f) / 256.f; // 0 at the bottom edge
		return Shade(Ramp(T, { {0.f, 0.70f}, {0.26f, 0.f}, {1.f, 0.f} }));
	});
	UTexture2D* Radial = MakeTexture(128, 128, [&](int32 X, int32 Y) {
		const float Dx = (X + 0.5f) / 64.f - 1.f;
		const float Dy = (Y + 0.5f) / 64.f - 1.f;
		const float R = FMath::Sqrt(Dx * Dx + Dy * Dy);
		const float A = FMath::Clamp(1.f - R, 0.f, 1.f);
		return Shade(A * A * (3.f - 2.f * A)); // smoothstep falloff, no visible edge
	});
	UTexture2D* Fade = MakeTexture(256, 1, [&](int32 X, int32) {
		const float T = (X + 0.5f) / 256.f;
		return FColor(255, 255, 255, ToByte(1.f - T));
	});
	for (UTexture2D* T : { Left, Bottom, Radial, Fade })
	{
		if (T)
		{
			S.Textures.Add(T);
		}
	}
	S.ScrimLeft = ImageBrush(Left, FVector2D(256, 1));
	S.ScrimBottom = ImageBrush(Bottom, FVector2D(1, 256));
	S.Plate = ImageBrush(Radial, FVector2D(128, 128));
	S.FadeRight = ImageBrush(Fade, FVector2D(256, 1));
}

void FBRUIStyle::Shutdown()
{
	if (!GStyle)
	{
		return;
	}
	for (UTexture2D* T : GStyle->Textures)
	{
		if (T)
		{
			T->RemoveFromRoot();
		}
	}
	GStyle.Reset();
}

bool FBRUIStyle::IsInitialized()
{
	return GStyle.IsValid();
}

FLinearColor FBRUIStyle::Ink(float Alpha) { return FromSrgb(0x0a, 0x0a, 0x09, Alpha); }
FLinearColor FBRUIStyle::Paper(float Alpha) { return FromSrgb(0xec, 0xe6, 0xd6, Alpha); }
FLinearColor FBRUIStyle::Accent(float Alpha) { return FromSrgb(0xe4, 0xcc, 0x7e, Alpha); }
FLinearColor FBRUIStyle::Warn(float Alpha) { return FromSrgb(0xd0, 0x69, 0x4e, Alpha); }
FLinearColor FBRUIStyle::Ok(float Alpha) { return FromSrgb(0x9f, 0xb9, 0x8a, Alpha); }

FSlateFontInfo FBRUIStyle::Font(EBRFont Face, float SizePx, float TrackingEm)
{
	Initialize();
	FSlateFontInfo F = GStyle->BaseFonts[static_cast<int32>(Face)];
	F.Size = SizePx * 0.75f; // Slate renders font points at 96 DPI: 1 px = 0.75 pt
	F.LetterSpacing = FMath::RoundToInt(TrackingEm * 1000.f); // 1/1000 em
	return F;
}

#define BR_BRUSH(Name) const FSlateBrush* FBRUIStyle::Name() { Initialize(); return GStyle->Name.Get(); }
BR_BRUSH(Solid)
BR_BRUSH(None)
BR_BRUSH(KeyCap)
BR_BRUSH(Outline)
BR_BRUSH(OutlineRule)
BR_BRUSH(OutlineAccent)
BR_BRUSH(Dot)
BR_BRUSH(ScrimLeft)
BR_BRUSH(ScrimBottom)
BR_BRUSH(Plate)
BR_BRUSH(FadeRight)
#undef BR_BRUSH
