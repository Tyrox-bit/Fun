#pragma once

#include "CoreMinimal.h"
#include "Misc/Attribute.h"
#include "Templates/Function.h"

class SWidget;

/**
 * One row of an option list (settings, expedition setup). Values are discrete options so every row
 * works the same with mouse, keyboard and gamepad: left/right changes, up/down moves.
 */
struct FBRFormRow
{
	FName Id;
	/** Heading shown above the first row of a group (settings). Empty = no heading. */
	FText Group;
	FText Label;
	/** Long explanation for the side panel. */
	FText Description;
	/** Short inline text to the right of the value (expedition setup style). */
	TAttribute<FText> Hint;
	TArray<FText> Options;
	TFunction<int32()> Get;
	TFunction<void(int32)> Set;
	/** Overrides the displayed value (e.g. a seed in hex). Options/Get/Set still drive the arrows. */
	TFunction<FText()> ValueText;
	/** Relative cost estimates for the side panel, 0..5. -1 hides the meter. */
	int32 GpuCost = -1;
	int32 VramCost = -1;
	FText AppliesWhen;
	bool bSlider = false;
	bool bWrap = false;
	/** Optional widget shown below the row (canon cards, seed entry). */
	TSharedPtr<SWidget> Extra;

	int32 Num() const { return Options.Num(); }
	int32 Current() const { return Get ? FMath::Clamp(Get(), 0, FMath::Max(0, Options.Num() - 1)) : 0; }
	FText CurrentText() const
	{
		if (ValueText)
		{
			return ValueText();
		}
		return Options.IsValidIndex(Current()) ? Options[Current()] : FText::GetEmpty();
	}
};
