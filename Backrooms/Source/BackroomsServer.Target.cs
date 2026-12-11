using UnrealBuildTool;

// Dedicated server target. Building it requires a source build of Unreal Engine
// (the launcher/binary engine cannot build server targets). Not needed for listen-server co-op tests.
public class BackroomsServerTarget : TargetRules
{
	public BackroomsServerTarget(TargetInfo Target) : base(Target)
	{
		Type = TargetType.Server;
		DefaultBuildSettings = BuildSettingsVersion.Latest;
		IncludeOrderVersion = EngineIncludeOrderVersion.Latest;
		ExtraModuleNames.AddRange(new string[] { "BackroomsCore", "Backrooms" });
	}
}
