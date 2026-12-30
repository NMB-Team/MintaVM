set(MINTA_ALLOCATOR "auto" CACHE STRING "Native allocator: auto, mimalloc or system")
set_property(CACHE MINTA_ALLOCATOR PROPERTY STRINGS auto mimalloc system)
if(NOT MINTA_ALLOCATOR MATCHES "^(auto|mimalloc|system)$")
    message(FATAL_ERROR "MINTA_ALLOCATOR must be auto, mimalloc or system")
endif()

set(MINTA_USE_MIMALLOC OFF)
if(MINTA_ALLOCATOR STREQUAL "mimalloc")
    set(MINTA_USE_MIMALLOC ON)
elseif(MINTA_ALLOCATOR STREQUAL "auto" AND NOT MINTA_WINDOWS_LEGACY
    AND BUILD_SHARED_LIBS AND CMAKE_SIZEOF_VOID_P EQUAL 8
    AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64|aarch64|ARM64|arm64)$"
    AND (CMAKE_SYSTEM_NAME STREQUAL "Linux" OR MSVC))
    set(MINTA_USE_MIMALLOC ON)
endif()

if(MINTA_USE_MIMALLOC)
    if(NOT BUILD_SHARED_LIBS OR CMAKE_SIZEOF_VOID_P LESS 8 OR NOT CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|amd64|aarch64|ARM64|arm64)$"
        OR NOT (CMAKE_SYSTEM_NAME STREQUAL "Linux" OR MSVC))
        message(FATAL_ERROR "mimalloc is enabled only on shared Linux and MSVC x64/arm64 builds; use MINTA_ALLOCATOR=system")
    endif()

    include(FetchContent)
    FetchContent_Declare(minta_mimalloc
        URL https://github.com/microsoft/mimalloc/archive/refs/tags/v3.7.3.tar.gz
        URL_HASH SHA256=c588f4c202a6e009258125f163b4964a435aa2c9abc0f158de2a7c8d2682e684
        SOURCE_SUBDIR _minta_populate_only
    )
    FetchContent_MakeAvailable(minta_mimalloc)

    set(MI_OVERRIDE OFF CACHE BOOL "" FORCE)
    set(MI_OVERRIDE_CXX OFF CACHE BOOL "" FORCE)
    set(MI_WIN_REDIRECT OFF CACHE BOOL "" FORCE)
    set(MI_OPT_ARCH OFF CACHE STRING "" FORCE)
    set(MI_OPT_SIMD OFF CACHE BOOL "" FORCE)
    set(MI_BUILD_STATIC ON CACHE BOOL "" FORCE)
    set(MI_BUILD_SHARED OFF CACHE BOOL "" FORCE)
    set(MI_BUILD_OBJECT OFF CACHE BOOL "" FORCE)
    set(MI_BUILD_TESTS OFF CACHE BOOL "" FORCE)
    add_subdirectory("${minta_mimalloc_SOURCE_DIR}" "${minta_mimalloc_BINARY_DIR}" EXCLUDE_FROM_ALL)
    set_target_properties(mimalloc-static PROPERTIES C_STANDARD 11 C_VISIBILITY_PRESET hidden CXX_VISIBILITY_PRESET hidden)
    install(FILES "${minta_mimalloc_SOURCE_DIR}/LICENSE"
        DESTINATION "${CMAKE_INSTALL_DATADIR}/licenses/mimalloc")

    message(STATUS "Minta native allocator: mimalloc 3.7.3")
else()
    message(STATUS "Minta native allocator: system")
endif()
