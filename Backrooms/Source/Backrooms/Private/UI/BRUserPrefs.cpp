#include "UI/BRUserPrefs.h"

#include "AudioDevice.h"
#include "Engine/Engine.h"
#include "Misc/ConfigCacheIni.h"

namespace
{
	const TCHAR* Section = TEXT("Backrooms.Preferences");
	bool GLoaded = false;
}

FBRUserPrefs& FBRUserPrefs::Get()
{
	static FBRUserPrefs Prefs;
	if (!GLoaded)
	{
		GLoaded = true;
		Prefs.Load();
	}
	return Prefs;
}

FSimpleMulticastDelegate& FBRUserPrefs::OnChanged()
{
	static FSimpleMulticastDelegate Delegate;
	return Delegate;
}

void FBRUserPrefs::Load()
{
	if (!GConfig)
	{
		return;
	}
	const FString& Ini = GGameUserSettingsIni;
	GConfig->GetFloat(Section, TEXT("BrightnessEV"), BrightnessEV, Ini);
	GConfig->GetInt(Section, TEXT("FilmGrain"), FilmGrain, Ini);
	GConfig->GetBool(Section, TEXT("MotionBlur"), bMotionBlur, Ini);
	GConfig->GetInt(Section, TEXT("LampShadows"), LampShadows, Ini);
	GConfig->GetFloat(Section, TEXT("MouseSensitivity"), MouseSensitivity, Ini);
	GConfig->GetBool(Section, TEXT("InvertY"), bInvertY, Ini);
	GConfig->GetFloat(Section, TEXT("FieldOfView"), FieldOfView, Ini);
	GConfig->GetBool(Section, TEXT("ReduceFlicker"), bReduceFlicker, Ini);
	GConfig->GetFloat(Section, TEXT("HudScale"), HudScale, Ini);
	GConfig->GetBool(Section, TEXT("ShowReticle"), bShowReticle, Ini);
	GConfig->GetFloat(Section, TEXT("MasterVolume"), MasterVolume, Ini);

	// Never trust a hand-edited ini.
	BrightnessEV = FMath::Clamp(BrightnessEV, -2.f, 2.f);
	FilmGrain = FMath::Clamp(FilmGrain, 0, 2);
	LampShadows = FMath::Clamp(LampShadows, 0, 2);
	MouseSensitivity = FMath::Clamp(MouseSensitivity, 0.25f, 3.f);
	FieldOfView = FMath::Clamp(FieldOfView, 80.f, 110.f);
	HudScale = FMath::Clamp(HudScale, 0.85f, 1.3f);
	MasterVolume = FMath::Clamp(MasterVolume, 0.f, 1.f);
}

void FBRUserPrefs::Save() const
{
	if (!GConfig)
	{
		return;
	}
	const FString& Ini = GGameUserSettingsIni;
	GConfig->SetFloat(Section, TEXT("BrightnessEV"), BrightnessEV, Ini);
	GConfig->SetInt(Section, TEXT("FilmGrain"), FilmGrain, Ini);
	GConfig->SetBool(Section, TEXT("MotionBlur"), bMotionBlur, Ini);
	GConfig->SetInt(Section, TEXT("LampShadows"), LampShadows, Ini);
	GConfig->SetFloat(Section, TEXT("MouseSensitivity"), MouseSensitivity, Ini);
	GConfig->SetBool(Section, TEXT("InvertY"), bInvertY, Ini);
	GConfig->SetFloat(Section, TEXT("FieldOfView"), FieldOfView, Ini);
	GConfig->SetBool(Section, TEXT("ReduceFlicker"), bReduceFlicker, Ini);
	GConfig->SetFloat(Section, TEXT("HudScale"), HudScale, Ini);
	GConfig->SetBool(Section, TEXT("ShowReticle"), bShowReticle, Ini);
	GConfig->SetFloat(Section, TEXT("MasterVolume"), MasterVolume, Ini);
	GConfig->Flush(false, Ini);
}

void FBRUserPrefs::ApplyGlobal() const
{
	if (GEngine)
	{
		if (FAudioDevice* Audio = GEngine->GetMainAudioDeviceRaw())
		{
			Audio->SetTransientPrimaryVolume(MasterVolume);
		}
	}
}
