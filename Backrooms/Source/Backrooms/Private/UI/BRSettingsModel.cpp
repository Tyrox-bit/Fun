#include "UI/BRSettingsModel.h"

#include "Engine/Engine.h"
#include "GameFramework/GameUserSettings.h"
#include "Kismet/KismetSystemLibrary.h"
#include "UI/BRUserPrefs.h"

#define LOCTEXT_NAMESPACE "BRSettings"

namespace
{
	UGameUserSettings* GameSettings()
	{
		return GEngine ? GEngine->GetGameUserSettings() : nullptr;
	}

	void ApplyEngine(bool bResolution = false)
	{
		if (UGameUserSettings* S = GameSettings())
		{
			if (bResolution)
			{
				S->ApplyResolutionSettings(false);
			}
			S->ApplyNonResolutionSettings();
			S->SaveSettings();
		}
	}

	void PrefsChanged()
	{
		const FBRUserPrefs& P = FBRUserPrefs::Get();
		P.Save();
		P.ApplyGlobal();
		FBRUserPrefs::OnChanged().Broadcast();
	}

	TArray<FText> Quality()
	{
		return { LOCTEXT("Low", "Low"), LOCTEXT("Medium", "Medium"), LOCTEXT("High", "High"), LOCTEXT("Epic", "Epic") };
	}

	TArray<FText> OffOn()
	{
		return { LOCTEXT("Off", "Off"), LOCTEXT("On", "On") };
	}

	/** Evenly spaced numeric steps; Format turns a value into its label (FString::Printf needs a literal). */
	TArray<FText> Steps(float Min, float Max, float Step, TFunctionRef<FString(float)> Format)
	{
		TArray<FText> Out;
		const int32 Count = FMath::RoundToInt((Max - Min) / Step) + 1;
		for (int32 I = 0; I < Count; ++I)
		{
			Out.Add(FText::FromString(Format(Min + I * Step)));
		}
		return Out;
	}

	int32 StepIndex(float Value, float Min, float Step) { return FMath::RoundToInt((Value - Min) / Step); }

	FBRFormRow EngineQuality(FName Id, FText Group, FText Label, FText Description, int32 Gpu, int32 Vram,
		TFunction<int32(UGameUserSettings&)> Get, TFunction<void(UGameUserSettings&, int32)> Set)
	{
		FBRFormRow R;
		R.Id = Id;
		R.Group = MoveTemp(Group);
		R.Label = MoveTemp(Label);
		R.Description = MoveTemp(Description);
		R.Options = Quality();
		R.GpuCost = Gpu;
		R.VramCost = Vram;
		R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
		R.Get = [Get]() { UGameUserSettings* S = GameSettings(); return S ? FMath::Clamp(Get(*S), 0, 3) : 2; };
		R.Set = [Set](int32 V) { if (UGameUserSettings* S = GameSettings()) { Set(*S, V); ApplyEngine(); } };
		return R;
	}

	TArray<FBRFormRow> GraphicsRows()
	{
		TArray<FBRFormRow> Rows;
		{
			FBRFormRow R;
			R.Id = TEXT("Preset");
			R.Group = LOCTEXT("GroupPreset", "Preset");
			R.Label = LOCTEXT("QualityPreset", "Quality preset");
			R.Description = LOCTEXT("QualityPresetDesc", "Sets every quality option below at once. High is the target for an RTX 4060 class GPU at 1440p with upscaling. Changing any single option afterwards turns the preset into Custom.");
			R.Options = Quality();
			R.Options.Add(LOCTEXT("Custom", "Custom"));
			R.GpuCost = 3;
			R.VramCost = 3;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { UGameUserSettings* S = GameSettings(); const int32 L = S ? S->GetOverallScalabilityLevel() : 2; return (L >= 0 && L <= 3) ? L : 4; };
			R.Set = [](int32 V) { if (UGameUserSettings* S = GameSettings(); S && V >= 0 && V <= 3) { S->SetOverallScalabilityLevel(V); ApplyEngine(); } };
			Rows.Add(MoveTemp(R));
		}
		{
			static const float Scales[] = { 100.f, 77.f, 67.f, 58.f, 50.f };
			FBRFormRow R;
			R.Id = TEXT("Upscaling");
			R.Label = LOCTEXT("Upscaling", "Resolution scaling");
			R.Description = LOCTEXT("UpscalingDesc", "Renders fewer pixels and reconstructs the image with Temporal Super Resolution. Quality is the recommended trade-off; Native renders every pixel.");
			R.Options = { LOCTEXT("Native", "Native \u00B7 100%"), LOCTEXT("TsrUltra", "TSR \u00B7 Ultra quality 77%"), LOCTEXT("TsrQuality", "TSR \u00B7 Quality 67%"),
				LOCTEXT("TsrBalanced", "TSR \u00B7 Balanced 58%"), LOCTEXT("TsrPerf", "TSR \u00B7 Performance 50%") };
			R.GpuCost = 4;
			R.VramCost = 1;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []()
			{
				float Norm = 0.f, Value = 100.f, Min = 0.f, Max = 0.f;
				if (UGameUserSettings* S = GameSettings())
				{
					S->GetResolutionScaleInformationEx(Norm, Value, Min, Max);
				}
				int32 Best = 0;
				for (int32 I = 1; I < static_cast<int32>(UE_ARRAY_COUNT(Scales)); ++I)
				{
					Best = FMath::Abs(Scales[I] - Value) < FMath::Abs(Scales[Best] - Value) ? I : Best;
				}
				return Best;
			};
			R.Set = [](int32 V) { if (UGameUserSettings* S = GameSettings()) { S->SetResolutionScaleValueEx(Scales[FMath::Clamp(V, 0, 4)]); ApplyEngine(); } };
			Rows.Add(MoveTemp(R));
		}
		Rows.Add(EngineQuality(TEXT("GI"), LOCTEXT("GroupLighting", "Lighting"), LOCTEXT("GI", "Global illumination"),
			LOCTEXT("GIDesc", "How light bounces off carpet and wallpaper: most of what makes the rooms feel real, the yellow cast and the soft falloff into corners. High and Epic use Lumen; Low falls back to a much flatter approximation."),
			4, 2, [](UGameUserSettings& S) { return S.GetGlobalIlluminationQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetGlobalIlluminationQuality(V); }));
		Rows.Add(EngineQuality(TEXT("Shadows"), FText::GetEmpty(), LOCTEXT("Shadows", "Shadows"),
			LOCTEXT("ShadowsDesc", "Resolution and softness of shadows from walls and pillars (Virtual Shadow Maps on High and Epic)."),
			3, 3, [](UGameUserSettings& S) { return S.GetShadowQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetShadowQuality(V); }));
		{
			FBRFormRow R;
			R.Id = TEXT("LampShadows");
			R.Label = LOCTEXT("LampShadows", "Light fixtures casting shadows");
			R.Description = LOCTEXT("LampShadowsDesc", "Each ceiling light can cast its own shadow. Only the fixtures nearest to you do, because hundreds of shadowed lights would not run on any GPU. More fixtures give deeper corners and pillar shadows.");
			R.Options = { LOCTEXT("None", "None"), LOCTEXT("Nearest4", "Nearest 4"), LOCTEXT("Nearest8", "Nearest 8") };
			R.GpuCost = 3;
			R.VramCost = 1;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return FBRUserPrefs::Get().LampShadows; };
			R.Set = [](int32 V) { FBRUserPrefs::Get().LampShadows = FMath::Clamp(V, 0, 2); PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		Rows.Add(EngineQuality(TEXT("Reflections"), FText::GetEmpty(), LOCTEXT("Reflections", "Reflections"),
			LOCTEXT("ReflectionsDesc", "Glossy reflections on the light diffusers and painted metal. The rooms are mostly matte, so this is a cheap place to save performance."),
			2, 1, [](UGameUserSettings& S) { return S.GetReflectionQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetReflectionQuality(V); }));
		Rows.Add(EngineQuality(TEXT("Textures"), LOCTEXT("GroupDetail", "Detail"), LOCTEXT("Textures", "Textures"),
			LOCTEXT("TexturesDesc", "Texture resolution of carpet, wallpaper and ceiling tiles. Mostly a video memory setting: lower it first if you see stutter on an 8 GB card."),
			1, 5, [](UGameUserSettings& S) { return S.GetTextureQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetTextureQuality(V); }));
		Rows.Add(EngineQuality(TEXT("PostProcess"), FText::GetEmpty(), LOCTEXT("PostProcess", "Post-processing"),
			LOCTEXT("PostProcessDesc", "Bloom around the fluorescent tubes, depth of field and the quality of the auto exposure."),
			2, 1, [](UGameUserSettings& S) { return S.GetPostProcessingQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetPostProcessingQuality(V); }));
		Rows.Add(EngineQuality(TEXT("Effects"), FText::GetEmpty(), LOCTEXT("Effects", "Effects"),
			LOCTEXT("EffectsDesc", "Particles and translucency: dust in the light, haze."),
			1, 1, [](UGameUserSettings& S) { return S.GetVisualEffectQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetVisualEffectQuality(V); }));
		Rows.Add(EngineQuality(TEXT("ViewDistance"), FText::GetEmpty(), LOCTEXT("ViewDistance", "View distance"),
			LOCTEXT("ViewDistanceDesc", "How far geometry keeps full detail. The rooms stream around you either way; this mostly affects the far end of long halls."),
			2, 2, [](UGameUserSettings& S) { return S.GetViewDistanceQuality(); }, [](UGameUserSettings& S, int32 V) { S.SetViewDistanceQuality(V); }));
		return Rows;
	}

	TArray<FBRFormRow> DisplayRows()
	{
		TArray<FBRFormRow> Rows;
		{
			FBRFormRow R;
			R.Id = TEXT("WindowMode");
			R.Group = LOCTEXT("GroupScreen", "Screen");
			R.Label = LOCTEXT("WindowMode", "Window mode");
			R.Description = LOCTEXT("WindowModeDesc", "Fullscreen gives the lowest latency. Windowed fullscreen switches to other programs instantly.");
			R.Options = { LOCTEXT("Fullscreen", "Fullscreen"), LOCTEXT("WindowedFullscreen", "Windowed fullscreen"), LOCTEXT("Windowed", "Windowed") };
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { UGameUserSettings* S = GameSettings(); return S ? static_cast<int32>(S->GetFullscreenMode()) : 1; };
			R.Set = [](int32 V) { if (UGameUserSettings* S = GameSettings()) { S->SetFullscreenMode(static_cast<EWindowMode::Type>(FMath::Clamp(V, 0, 2))); ApplyEngine(true); } };
			Rows.Add(MoveTemp(R));
		}
		{
			TArray<FIntPoint> Resolutions;
			UKismetSystemLibrary::GetSupportedFullscreenResolutions(Resolutions);
			if (Resolutions.Num() > 0)
			{
				FBRFormRow R;
				R.Id = TEXT("Resolution");
				R.Label = LOCTEXT("Resolution", "Resolution");
				R.Description = LOCTEXT("ResolutionDesc", "Output resolution. Use resolution scaling on the Graphics tab to trade sharpness for performance instead of lowering this.");
				for (const FIntPoint& P : Resolutions)
				{
					R.Options.Add(FText::FromString(FString::Printf(TEXT("%d \u00D7 %d"), P.X, P.Y)));
				}
				R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
				R.Get = [Resolutions]()
				{
					const FIntPoint Cur = GameSettings() ? GameSettings()->GetScreenResolution() : FIntPoint::ZeroValue;
					const int32 Found = Resolutions.IndexOfByKey(Cur);
					return Found == INDEX_NONE ? Resolutions.Num() - 1 : Found;
				};
				R.Set = [Resolutions](int32 V) { if (UGameUserSettings* S = GameSettings(); S && Resolutions.IsValidIndex(V)) { S->SetScreenResolution(Resolutions[V]); ApplyEngine(true); } };
				Rows.Add(MoveTemp(R));
			}
		}
		{
			FBRFormRow R;
			R.Id = TEXT("VSync");
			R.Label = LOCTEXT("VSync", "Vertical sync");
			R.Description = LOCTEXT("VSyncDesc", "Removes tearing at the cost of some input latency.");
			R.Options = OffOn();
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return GameSettings() && GameSettings()->IsVSyncEnabled() ? 1 : 0; };
			R.Set = [](int32 V) { if (UGameUserSettings* S = GameSettings()) { S->SetVSyncEnabled(V == 1); ApplyEngine(); } };
			Rows.Add(MoveTemp(R));
		}
		{
			static const float Limits[] = { 30.f, 60.f, 120.f, 144.f, 0.f };
			FBRFormRow R;
			R.Id = TEXT("FrameLimit");
			R.Label = LOCTEXT("FrameLimit", "Frame rate limit");
			R.Description = LOCTEXT("FrameLimitDesc", "Caps the frame rate. A stable 60 feels smoother than an uneven 75.");
			R.Options = { FText::FromString(TEXT("30")), FText::FromString(TEXT("60")), FText::FromString(TEXT("120")), FText::FromString(TEXT("144")), LOCTEXT("Unlimited", "Unlimited") };
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []()
			{
				const float L = GameSettings() ? GameSettings()->GetFrameRateLimit() : 0.f;
				for (int32 I = 0; I < static_cast<int32>(UE_ARRAY_COUNT(Limits)); ++I)
				{
					if (FMath::IsNearlyEqual(L, Limits[I], 0.5f))
					{
						return I;
					}
				}
				return 4;
			};
			R.Set = [](int32 V) { if (UGameUserSettings* S = GameSettings()) { S->SetFrameRateLimit(Limits[FMath::Clamp(V, 0, 4)]); ApplyEngine(); } };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("Brightness");
			R.Group = LOCTEXT("GroupImage", "Image");
			R.Label = LOCTEXT("Brightness", "Brightness");
			R.Description = LOCTEXT("BrightnessDesc", "Shifts the camera exposure. The rooms are meant to look slightly overexposed; lower this if the walls clip to flat yellow on your display.");
			R.Options = Steps(-2.f, 2.f, 0.25f, [](float V) { return FString::Printf(TEXT("%+.2f EV"), V); });
			R.bSlider = true;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return StepIndex(FBRUserPrefs::Get().BrightnessEV, -2.f, 0.25f); };
			R.Set = [](int32 V) { FBRUserPrefs::Get().BrightnessEV = -2.f + 0.25f * FMath::Clamp(V, 0, 16); PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("FilmGrain");
			R.Label = LOCTEXT("FilmGrain", "Film grain");
			R.Description = LOCTEXT("FilmGrainDesc", "Fine sensor noise. Subtle grain hides banding in the large flat walls.");
			R.Options = { LOCTEXT("Off", "Off"), LOCTEXT("Subtle", "Subtle"), LOCTEXT("Strong", "Strong") };
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return FBRUserPrefs::Get().FilmGrain; };
			R.Set = [](int32 V) { FBRUserPrefs::Get().FilmGrain = FMath::Clamp(V, 0, 2); PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("MotionBlur");
			R.Label = LOCTEXT("MotionBlur", "Motion blur");
			R.Description = LOCTEXT("MotionBlurDesc", "Off by default: blur makes fast turns in identical rooms harder to read and can cause discomfort.");
			R.Options = OffOn();
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return FBRUserPrefs::Get().bMotionBlur ? 1 : 0; };
			R.Set = [](int32 V) { FBRUserPrefs::Get().bMotionBlur = V == 1; PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		return Rows;
	}

	TArray<FBRFormRow> AudioRows()
	{
		TArray<FBRFormRow> Rows;
		FBRFormRow R;
		R.Id = TEXT("MasterVolume");
		R.Group = LOCTEXT("GroupVolume", "Volume");
		R.Label = LOCTEXT("MasterVolume", "Master volume");
		R.Description = LOCTEXT("MasterVolumeDesc", "Overall loudness. The fluorescent hum is quiet on purpose: if you cannot hear it in a quiet room, raise this rather than your system volume.");
		R.Options = Steps(0.f, 1.f, 0.05f, [](float V) { return FString::Printf(TEXT("%.0f %%"), V * 100.f); });
		R.bSlider = true;
		R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
		R.Get = []() { return StepIndex(FBRUserPrefs::Get().MasterVolume, 0.f, 0.05f); };
		R.Set = [](int32 V) { FBRUserPrefs::Get().MasterVolume = 0.05f * FMath::Clamp(V, 0, 20); PrefsChanged(); };
		Rows.Add(MoveTemp(R));
		return Rows;
	}

	TArray<FBRFormRow> ControlsRows()
	{
		TArray<FBRFormRow> Rows;
		{
			FBRFormRow R;
			R.Id = TEXT("Sensitivity");
			R.Group = LOCTEXT("GroupLook", "Look");
			R.Label = LOCTEXT("Sensitivity", "Look sensitivity");
			R.Description = LOCTEXT("SensitivityDesc", "Multiplies mouse and stick look speed.");
			R.Options = Steps(0.25f, 3.f, 0.05f, [](float V) { return FString::Printf(TEXT("%.2f\u00D7"), V); });
			R.bSlider = true;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return StepIndex(FBRUserPrefs::Get().MouseSensitivity, 0.25f, 0.05f); };
			R.Set = [](int32 V) { FBRUserPrefs::Get().MouseSensitivity = 0.25f + 0.05f * FMath::Clamp(V, 0, 55); PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("InvertY");
			R.Label = LOCTEXT("InvertY", "Invert vertical look");
			R.Description = LOCTEXT("InvertYDesc", "Pushing forward looks down.");
			R.Options = OffOn();
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return FBRUserPrefs::Get().bInvertY ? 1 : 0; };
			R.Set = [](int32 V) { FBRUserPrefs::Get().bInvertY = V == 1; PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("FOV");
			R.Label = LOCTEXT("FOV", "Field of view");
			R.Description = LOCTEXT("FOVDesc", "Horizontal field of view. 90 degrees is the default; wider views make the rooms feel larger and emptier.");
			R.Options = Steps(80.f, 110.f, 5.f, [](float V) { return FString::Printf(TEXT("%.0f\u00B0"), V); });
			R.bSlider = true;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return StepIndex(FBRUserPrefs::Get().FieldOfView, 80.f, 5.f); };
			R.Set = [](int32 V) { FBRUserPrefs::Get().FieldOfView = 80.f + 5.f * FMath::Clamp(V, 0, 6); PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		return Rows;
	}

	TArray<FBRFormRow> AccessibilityRows()
	{
		TArray<FBRFormRow> Rows;
		{
			FBRFormRow R;
			R.Id = TEXT("ReduceFlicker");
			R.Group = LOCTEXT("GroupComfort", "Comfort");
			R.Label = LOCTEXT("ReduceFlicker", "Reduce flicker");
			R.Description = LOCTEXT("ReduceFlickerDesc", "Some ceiling lights are broken and flicker. With this on they glow steadily at reduced brightness instead. Recommended for anyone sensitive to flashing light.");
			R.Options = OffOn();
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return FBRUserPrefs::Get().bReduceFlicker ? 1 : 0; };
			R.Set = [](int32 V) { FBRUserPrefs::Get().bReduceFlicker = V == 1; PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("Reticle");
			R.Label = LOCTEXT("Reticle", "Centre dot");
			R.Description = LOCTEXT("ReticleDesc", "A small dot in the centre of the screen. Helps against motion sickness.");
			R.Options = OffOn();
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return FBRUserPrefs::Get().bShowReticle ? 1 : 0; };
			R.Set = [](int32 V) { FBRUserPrefs::Get().bShowReticle = V == 1; PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		{
			FBRFormRow R;
			R.Id = TEXT("HudScale");
			R.Group = LOCTEXT("GroupText", "Text");
			R.Label = LOCTEXT("HudScale", "Interface scale");
			R.Description = LOCTEXT("HudScaleDesc", "Size of all interface text and elements.");
			R.Options = Steps(0.85f, 1.3f, 0.05f, [](float V) { return FString::Printf(TEXT("%.0f %%"), V * 100.f); });
			R.bSlider = true;
			R.AppliesWhen = LOCTEXT("Immediately", "Immediately");
			R.Get = []() { return StepIndex(FBRUserPrefs::Get().HudScale, 0.85f, 0.05f); };
			R.Set = [](int32 V) { FBRUserPrefs::Get().HudScale = 0.85f + 0.05f * FMath::Clamp(V, 0, 9); PrefsChanged(); };
			Rows.Add(MoveTemp(R));
		}
		return Rows;
	}
}

FText BRSettings::TabName(ETab Tab)
{
	switch (Tab)
	{
	case ETab::Graphics:      return LOCTEXT("TabGraphics", "Graphics");
	case ETab::Display:       return LOCTEXT("TabDisplay", "Display");
	case ETab::Audio:         return LOCTEXT("TabAudio", "Audio");
	case ETab::Controls:      return LOCTEXT("TabControls", "Controls");
	case ETab::Accessibility: return LOCTEXT("TabAccessibility", "Accessibility");
	default:                  return FText::GetEmpty();
	}
}

TArray<FBRFormRow> BRSettings::Build(ETab Tab)
{
	switch (Tab)
	{
	case ETab::Graphics:      return GraphicsRows();
	case ETab::Display:       return DisplayRows();
	case ETab::Audio:         return AudioRows();
	case ETab::Controls:      return ControlsRows();
	case ETab::Accessibility: return AccessibilityRows();
	default:                  return {};
	}
}

void BRSettings::ResetTab(ETab Tab)
{
	FBRUserPrefs& P = FBRUserPrefs::Get();
	const FBRUserPrefs D;
	switch (Tab)
	{
	case ETab::Graphics:
		if (UGameUserSettings* S = GameSettings())
		{
			S->SetOverallScalabilityLevel(2);
			S->SetResolutionScaleValueEx(67.f);
			ApplyEngine();
		}
		P.LampShadows = D.LampShadows;
		break;
	case ETab::Display:
		P.BrightnessEV = D.BrightnessEV;
		P.FilmGrain = D.FilmGrain;
		P.bMotionBlur = D.bMotionBlur;
		break;
	case ETab::Audio:
		P.MasterVolume = D.MasterVolume;
		break;
	case ETab::Controls:
		P.MouseSensitivity = D.MouseSensitivity;
		P.bInvertY = D.bInvertY;
		P.FieldOfView = D.FieldOfView;
		break;
	case ETab::Accessibility:
		P.bReduceFlicker = D.bReduceFlicker;
		P.bShowReticle = D.bShowReticle;
		P.HudScale = D.HudScale;
		break;
	default:
		break;
	}
	PrefsChanged();
}

#undef LOCTEXT_NAMESPACE
