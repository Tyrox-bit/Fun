#pragma once

#include "CoreMinimal.h"
#include "Fonts/SlateFontInfo.h"
#include "Styling/SlateBrush.h"
#include "Styling/SlateColor.h"

enum class EBRFont : uint8
{
	SansLight,
	Sans,
	SansMedium,
	SansSemiBold,
	CondMedium,
	CondSemiBold,
	Mono,
	MonoMedium,
	Count
};

/**
 * Design tokens of the Backrooms UI.
 *
 * Mirrors docs/design/mockups/ui_mockups.html (the :root block and the component rules): change both
 * together. All lengths are design pixels on a 1920x1080 canvas, which equals Slate units at the default
 * DPI curve (scale 1.0 at 1080p). Font sizes are given in pixels too and converted to Slate points here.
 *
 * Fonts: IBM Plex Sans / Sans Condensed / Mono (SIL Open Font License 1.1), Content/UI/Fonts.
 */
class BACKROOMS_API FBRUIStyle
{
public:
	/** Idempotent. Game thread, clients only (creates fonts and small transient gradient textures). */
	static void Initialize();
	static void Shutdown();
	static bool IsInitialized();

	// ---- colour (sRGB design values converted to linear) ------------------------------------
	static FLinearColor Ink(float Alpha = 1.f);      // #0a0a09
	static FLinearColor Paper(float Alpha = 1.f);    // #ece6d6, text
	static FLinearColor Paper2() { return Paper(0.64f); } // secondary text
	static FLinearColor Paper3() { return Paper(0.38f); } // labels
	static FLinearColor Paper4() { return Paper(0.18f); } // hairlines on dark, disabled
	static FLinearColor Rule() { return Paper(0.13f); }   // 1 px separators
	static FLinearColor Accent(float Alpha = 1.f);   // #e4cc7e, fluorescent yellow: focus and primary only
	static FLinearColor Warn(float Alpha = 1.f);     // #d0694e
	static FLinearColor Ok(float Alpha = 1.f);       // #9fb98a

	// ---- type ---------------------------------------------------------------------------------
	/** SizePx: CSS pixel size. TrackingEm: CSS letter-spacing in em (0.22 = 0.22em). */
	static FSlateFontInfo Font(EBRFont Face, float SizePx, float TrackingEm = 0.f);

	// ---- brushes ------------------------------------------------------------------------------
	static const FSlateBrush* Solid();          // white, tint with ColorAndOpacity / BorderBackgroundColor
	static const FSlateBrush* None();
	static const FSlateBrush* KeyCap();         // 1 px rounded outline, Paper4
	static const FSlateBrush* Outline();        // 1 px square outline, Paper4
	static const FSlateBrush* OutlineRule();    // 1 px square outline, Rule
	static const FSlateBrush* OutlineAccent();  // 1 px square outline, accent at 22 %
	static const FSlateBrush* Dot();            // filled circle (tint it)
	static const FSlateBrush* ScrimLeft();      // menu shade: dark on the left, clear by 72 % width
	static const FSlateBrush* ScrimBottom();    // dark at the bottom edge, clear by 26 % height
	static const FSlateBrush* Plate();          // radial legibility plate for HUD text on bright walls
	static const FSlateBrush* FadeRight();      // hairline that fades out to the right

	// ---- layout -------------------------------------------------------------------------------
	static constexpr float MarginX = 128.f;
	static constexpr float MarginY = 96.f;
	static constexpr float FooterY = 72.f;

	/** Default text shadow used on top of the 3D view (never on panels). */
	static FVector2D TextShadowOffset() { return FVector2D(0.0, 1.0); }
	static FLinearColor TextShadowColor() { return FLinearColor(0.f, 0.f, 0.f, 0.6f); }
};
