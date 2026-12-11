using UnrealBuildTool;

public class BackroomsEditorTarget : TargetRules
{
	public BackroomsEditorTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Editor;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.AddRange(new string[] { "BackroomsCore", "Backrooms" });
	}
}
