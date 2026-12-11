#pragma once

#include "CoreMinimal.h"
#include "InputCoreTypes.h"

/** Abstract UI actions, so every widget treats keyboard, WASD and gamepad identically. */
enum class EBRUIKey : uint8
{
	None,
	Up,
	Down,
	Left,
	Right,
	Accept,
	Back,
	TabNext,
	TabPrev,
	Reset
};

namespace BRUIInput
{
	BACKROOMS_API EBRUIKey Classify(const FKey& Key);
}
