#include "TestFramework.h"

#include <chrono>
#include <cstring>

int main(int Argc, char** Argv)
{
    const char* Filter = Argc > 1 ? Argv[1] : nullptr;
    int Run = 0;
    int FailedCases = 0;
    for (const brtest::FCase& Case : brtest::Registry())
    {
        if (Filter && !std::strstr(Case.Name, Filter))
        {
            continue;
        }
        const int Before = brtest::Failures();
        const auto T0 = std::chrono::steady_clock::now();
        Case.Fn();
        const auto Ms = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - T0).count();
        const bool bPassed = brtest::Failures() == Before;
        std::printf("[%s] %s (%.1f ms)\n", bPassed ? " OK " : "FAIL", Case.Name, Ms);
        ++Run;
        FailedCases += bPassed ? 0 : 1;
    }
    std::printf("\n%d test cases, %d failed, %d failed checks\n", Run, FailedCases, brtest::Failures());
    return FailedCases == 0 ? 0 : 1;
}
