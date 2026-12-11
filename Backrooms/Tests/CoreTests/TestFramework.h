// Tiny dependency-free test framework (no exceptions, matching the core's build flags).
#pragma once

#include <cstdio>
#include <functional>
#include <string>
#include <vector>

namespace brtest
{
    struct FCase
    {
        const char* Name;
        std::function<void()> Fn;
    };

    inline std::vector<FCase>& Registry()
    {
        static std::vector<FCase> Cases;
        return Cases;
    }

    inline int& Failures()
    {
        static int Count = 0;
        return Count;
    }

    struct FRegistrar
    {
        FRegistrar(const char* Name, std::function<void()> Fn) { Registry().push_back({Name, std::move(Fn)}); }
    };
}

#define BR_CONCAT2(A, B) A##B
#define BR_CONCAT(A, B) BR_CONCAT2(A, B)

#define TEST_CASE(Name)                                                                           \
    static void BR_CONCAT(TestFn_, __LINE__)();                                                   \
    static brtest::FRegistrar BR_CONCAT(TestReg_, __LINE__)(Name, &BR_CONCAT(TestFn_, __LINE__)); \
    static void BR_CONCAT(TestFn_, __LINE__)()

#define CHECK(Cond)                                                                    \
    do                                                                                 \
    {                                                                                  \
        if (!(Cond))                                                                   \
        {                                                                              \
            std::printf("    FAILED %s:%d: %s\n", __FILE__, __LINE__, #Cond);          \
            ++brtest::Failures();                                                      \
        }                                                                              \
    } while (0)

#define CHECK_MSG(Cond, ...)                                                           \
    do                                                                                 \
    {                                                                                  \
        if (!(Cond))                                                                   \
        {                                                                              \
            std::printf("    FAILED %s:%d: %s -- ", __FILE__, __LINE__, #Cond);        \
            std::printf(__VA_ARGS__);                                                  \
            std::printf("\n");                                                         \
            ++brtest::Failures();                                                      \
        }                                                                              \
    } while (0)

#define REQUIRE(Cond)                                                                  \
    do                                                                                 \
    {                                                                                  \
        if (!(Cond))                                                                   \
        {                                                                              \
            std::printf("    FAILED (fatal) %s:%d: %s\n", __FILE__, __LINE__, #Cond);  \
            ++brtest::Failures();                                                      \
            return;                                                                    \
        }                                                                              \
    } while (0)
