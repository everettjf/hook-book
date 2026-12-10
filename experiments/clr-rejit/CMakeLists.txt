cmake_minimum_required(VERSION 3.20)
project(ReJitEvidence LANGUAGES C CXX)

add_subdirectory("${RUNTIME_SOURCE}/src/tests/profiler/native" profiler)

if(WIN32)
    target_include_directories(Profiler BEFORE PRIVATE "${RUNTIME_SOURCE}/src/coreclr/inc")
    target_compile_definitions(Profiler PRIVATE WINDOWS HOST_WINDOWS)
elseif(APPLE AND CMAKE_SYSTEM_PROCESSOR STREQUAL "arm64")
    set(HAVE_ARC4RANDOM_BUF 1)
    configure_file("${RUNTIME_SOURCE}/src/native/minipal/minipalconfig.h.in"
        "${CMAKE_CURRENT_BINARY_DIR}/minipalconfig.h")
    target_include_directories(Profiler PRIVATE
        "${RUNTIME_SOURCE}/src/native" "${CMAKE_CURRENT_BINARY_DIR}")
    target_compile_definitions(Profiler PRIVATE
        HOST_ARM64 TARGET_ARM64 HOST_64BIT TARGET_64BIT
        HOST_OSX HOST_UNIX TARGET_OSX TARGET_UNIX PLATFORM_UNIX)
    target_sources(Profiler PRIVATE
        "${RUNTIME_SOURCE}/src/native/minipal/guid.c"
        "${RUNTIME_SOURCE}/src/native/minipal/random.c")
else()
    message(FATAL_ERROR "This fixture supports Windows x64 and ARM64 macOS.")
endif()
