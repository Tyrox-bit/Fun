#include "UI/BRUIInput.h"

EBRUIKey BRUIInput::Classify(const FKey& Key)
{
	if (Key == EKeys::Up || Key == EKeys::W || Key == EKeys::Gamepad_DPad_Up)
	{
		return EBRUIKey::Up;
	}
	if (Key == EKeys::Down || Key == EKeys::S || Key == EKeys::Gamepad_DPad_Down)
	{
		return EBRUIKey::Down;
	}
	if (Key == EKeys::Left || Key == EKeys::A || Key == EKeys::Gamepad_DPad_Left)
	{
		return EBRUIKey::Left;
	}
	if (Key == EKeys::Right || Key == EKeys::D || Key == EKeys::Gamepad_DPad_Right)
	{
		return EBRUIKey::Right;
	}
	if (Key == EKeys::Enter || Key == EKeys::SpaceBar || Key == EKeys::Gamepad_FaceButton_Bottom || Key == EKeys::Virtual_Accept)
	{
		return EBRUIKey::Accept;
	}
	if (Key == EKeys::Escape || Key == EKeys::BackSpace || Key == EKeys::Gamepad_FaceButton_Right || Key == EKeys::Virtual_Back)
	{
		return EBRUIKey::Back;
	}
	if (Key == EKeys::Tab || Key == EKeys::E || Key == EKeys::Gamepad_RightShoulder)
	{
		return EBRUIKey::TabNext;
	}
	if (Key == EKeys::Q || Key == EKeys::Gamepad_LeftShoulder)
	{
		return EBRUIKey::TabPrev;
	}
	if (Key == EKeys::R || Key == EKeys::Gamepad_FaceButton_Top)
	{
		return EBRUIKey::Reset;
	}
	return EBRUIKey::None;
}
