using UnrealBuildTool;

// Engine-independent deterministic core (pure C++20, no Unreal types).
// The same sources are built standalone by CMakeLists.txt for unit tests and CI.
public class BackroomsCore : ModuleRules
{
	public BackroomsCore(ReadOnlyTargetRules Target) : base(Target)
	{
		PCHUsage = PCHUsageMode.UseExplicitOrSharedPCHs;
		CppStandard = CppStandardVersion.Cpp20;
		bEnableExceptions = false;
		bUseRTTI = false;

		// "Core" only for the IMPLEMENT_MODULE boilerplate in BackroomsCoreModule.cpp.
		PublicDependencyModuleNames.Add("Core");
	}
}
