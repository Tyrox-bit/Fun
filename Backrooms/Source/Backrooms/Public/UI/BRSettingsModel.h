#pragma once

#include "CoreMinimal.h"
#include "UI/BRFormRow.h"

/**
 * The settings screen as data. Engine-backed rows read and write UGameUserSettings (saved to
 * GameUserSettings.ini by the engine); the rest read and write FBRUserPrefs.
 * Every Set applies immediately and saves: there is no "apply" button to forget.
 */
namespace BRSettings
{
	enum class ETab : uint8 { Graphics, Display, Audio, Controls, Accessibility, Count };

	BACKROOMS_API FText TabName(ETab Tab);
	BACKROOMS_API TArray<FBRFormRow> Build(ETab Tab);
	/** Restores the defaults of one tab (engine benchmark-free defaults for graphics). */
	BACKROOMS_API void ResetTab(ETab Tab);
}
