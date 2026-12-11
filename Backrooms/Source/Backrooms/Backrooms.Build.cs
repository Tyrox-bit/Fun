using UnrealBuildTool;

public class Backrooms : ModuleRules
{
	public Backrooms(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		CppStandard = CppStandardVersion.Cpp20;

		PublicDependencyModuleNames.AddRange(new string[]
		{
			"Core",
			"CoreUObject",
			"Engine",
			"InputCore",
			"EnhancedInput",
			"NetCore",
			"BackroomsCore"
		});

		PrivateDependencyModuleNames.AddRange(new string[]
		{
			"NavigationSystem",
			// Code-defined interface (Slate), clipboard, local address for hosting, project version string.
			"Slate",
			"SlateCore",
			"ApplicationCore",
			"Sockets",
			"EngineSettings"
		});
	}
}
