#pragma once

#include "CoreMinimal.h"

/**
 * Player preferences that UGameUserSettings does not cover. Stored in GameUserSettings.ini, section
 * [Backrooms.Preferences], so they live next to the engine's own user settings and survive patches.
 *
 * Consumers subscribe to OnChanged(): the Level 0 world manager (exposure, grain, motion blur, flicker),
 * the character (sensitivity, invert, field of view) and the HUD (scale, reticle).
 */
struct BACKROOMS_API FBRUserPrefs
{
	float BrightnessEV = 0.f;      // -2..+2 EV, applied as auto-exposure bias
	int32 FilmGrain = 1;           // 0 off, 1 subtle, 2 strong
	bool bMotionBlur = false;
	int32 LampShadows = 1;         // ceiling fixtures that cast shadows: 0 none, 1 nearest 4, 2 nearest 8
	float MouseSensitivity = 1.f;  // multiplier, 0.25..3
	bool bInvertY = false;
	float FieldOfView = 90.f;      // horizontal degrees, 80..110
	bool bReduceFlicker = false;   // accessibility: broken lights stay steady instead of strobing
	float HudScale = 1.f;          // 0.85..1.3
	bool bShowReticle = true;
	float MasterVolume = 1.f;      // 0..1

	static FBRUserPrefs& Get();
	void Load();
	void Save() const;

	/** Applies the settings that need no actor (audio). Safe to call repeatedly. */
	void ApplyGlobal() const;

	/** Broadcast after every change made through the settings UI. */
	static FSimpleMulticastDelegate& OnChanged();

	/** How many of the nearest ceiling fixtures cast shadows. */
	int32 ShadowedLampCount() const { return LampShadows == 0 ? 0 : (LampShadows == 1 ? 4 : 8); }

	/** Film grain intensity for the post-process volume. */
	float FilmGrainIntensity() const { return FilmGrain == 0 ? 0.f : (FilmGrain == 1 ? 0.12f : 0.3f); }
};
