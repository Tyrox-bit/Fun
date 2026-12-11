# Standalone build of the engine-independent BackroomsCore library, its unit tests and the
# command line tool. Unreal Build Tool ignores this file; UBT builds the same sources as the
# "BackroomsCore" module (see Source/BackroomsCore/BackroomsCore.Build.cs).
cmake_minimum_required(VERSION 3.20)
project(BackroomsCore LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 20)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)

option(BR_WARNINGS_AS_ERRORS "Treat warnings as errors" ON)

# Mirror Unreal's defaults: no exceptions, no RTTI.
if(MSVC)
    set(BR_FLAGS /W4 /GR- /EHs-c- /D_HAS_EXCEPTIONS=0)
    if(BR_WARNINGS_AS_ERRORS)
        list(APPEND BR_FLAGS /WX)
    endif()
else()
    set(BR_FLAGS -Wall -Wextra -Wpedantic -Wshadow -Wconversion -Wno-sign-conversion -fno-exceptions -fno-rtti)
    if(BR_WARNINGS_AS_ERRORS)
        list(APPEND BR_FLAGS -Werror)
    endif()
endif()

file(GLOB BR_CORE_SOURCES CONFIGURE_DEPENDS ${CMAKE_CURRENT_SOURCE_DIR}/Source/BackroomsCore/Private/*.cpp)
# The UE module boilerplate needs Unreal headers.
list(FILTER BR_CORE_SOURCES EXCLUDE REGEX "BackroomsCoreModule\\.cpp$")

add_library(BackroomsCore STATIC ${BR_CORE_SOURCES})
target_include_directories(BackroomsCore PUBLIC ${CMAKE_CURRENT_SOURCE_DIR}/Source/BackroomsCore/Public)
target_compile_options(BackroomsCore PRIVATE ${BR_FLAGS})

add_executable(BackroomsCoreTests Tests/CoreTests/TestMain.cpp
    Tests/CoreTests/TestHashRandom.cpp
    Tests/CoreTests/TestWfc.cpp
    Tests/CoreTests/TestJsonLore.cpp
    Tests/CoreTests/TestLevelGraph.cpp
    Tests/CoreTests/TestLevel0.cpp
    Tests/CoreTests/TestStreaming.cpp)
target_link_libraries(BackroomsCoreTests PRIVATE BackroomsCore)
target_compile_options(BackroomsCoreTests PRIVATE ${BR_FLAGS})
if(MSVC)
    # CHECK() on constexpr hashes folds to a constant on MSVC (C4127). Intended in tests; the library stays strict.
    target_compile_options(BackroomsCoreTests PRIVATE /wd4127)
endif()
target_compile_definitions(BackroomsCoreTests PRIVATE BR_LORE_DIR="${CMAKE_CURRENT_SOURCE_DIR}/Content/Lore")

add_executable(brcli Tools/CoreCLI/brcli.cpp)
target_link_libraries(brcli PRIVATE BackroomsCore)
target_compile_options(brcli PRIVATE ${BR_FLAGS})

enable_testing()
add_test(NAME BackroomsCoreTests COMMAND BackroomsCoreTests)
add_test(NAME LoreDatabaseValid COMMAND brcli lore-validate ${CMAKE_CURRENT_SOURCE_DIR}/Content/Lore)
