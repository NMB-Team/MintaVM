cmake_minimum_required(VERSION 3.21)

set(HL_VERSION_MAJOR 2)
set(HL_VERSION_MINOR 0)
set(HL_VERSION_PATCH 0)
set(HL_VERSION ${HL_VERSION_MAJOR}.${HL_VERSION_MINOR}.${HL_VERSION_PATCH})

cmake_policy(SET CMP0042 NEW)
if (${CMAKE_VERSION} VERSION_GREATER_EQUAL 3.24)
	cmake_policy(VERSION 3.24)
endif()

if(WIN32)
    set(CMAKE_SYSTEM_VERSION 10.0)
endif()
project(minta)

option(MINTA_WINDOWS_LEGACY "Target Windows 7 SP1 x64 with the VS 2022 toolset." OFF)
if(MINTA_WINDOWS_LEGACY)
    if(NOT WIN32 OR NOT MSVC OR NOT CMAKE_SYSTEM_PROCESSOR MATCHES "^(AMD64|amd64|x86_64)$"
        OR MSVC_VERSION LESS 1939 OR MSVC_VERSION GREATER_EQUAL 1950)
        message(FATAL_ERROR "MINTA_WINDOWS_LEGACY requires MSVC v143 (VS 2022 17.9 or later), targeting Windows x64.")
    endif()
    add_compile_definitions(WINVER=0x0601 _WIN32_WINNT=0x0601 MINTA_WINDOWS_LEGACY)
endif()

execute_process(
    COMMAND git rev-parse HEAD
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    OUTPUT_VARIABLE HL_COMMIT_SHA
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET
)
execute_process(
    COMMAND git log -1 --format=%s
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    OUTPUT_VARIABLE HL_COMMIT_NAME
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET
    ENCODING UTF-8
)
execute_process(
    COMMAND git log -1 --format=%cI
    WORKING_DIRECTORY ${CMAKE_CURRENT_SOURCE_DIR}
    OUTPUT_VARIABLE HL_COMMIT_DATE
    OUTPUT_STRIP_TRAILING_WHITESPACE
    ERROR_QUIET
)
if(NOT HL_COMMIT_SHA)
    set(HL_COMMIT_SHA unknown)
endif()
if(NOT HL_COMMIT_NAME)
    set(HL_COMMIT_NAME unknown)
endif()
if(NOT HL_COMMIT_DATE)
    set(HL_COMMIT_DATE unknown)
endif()
string(HEX "${HL_COMMIT_NAME}" HL_COMMIT_NAME_HEX)
string(REGEX REPLACE "(..)" "\\\\x\\1" HL_COMMIT_NAME_ESCAPED "${HL_COMMIT_NAME_HEX}")

if(MSVC)
    set(CMAKE_MSVC_RUNTIME_LIBRARY "MultiThreaded$<$<CONFIG:Debug>:Debug>")
    set(CMAKE_INTERPROCEDURAL_OPTIMIZATION_RELEASE ON)
    add_compile_options(
        $<$<CONFIG:Release>:/Oi>
        $<$<CONFIG:Release>:/Gy>
        $<$<CONFIG:Release>:/Ot>
        $<$<CONFIG:Release>:/Oy>
        $<$<CONFIG:Release>:/GT>
        $<$<CONFIG:Release>:/GS>
        $<$<CONFIG:Release>:/Zc:inline>
    )
    add_link_options(
        $<$<CONFIG:Release>:/OPT:REF>
        $<$<CONFIG:Release>:/OPT:ICF>
    )
endif()

include(GNUInstallDirs)
include(FindPkgConfig)
include(CTest)

set(WITH_VM_DEFAULT OFF)
if(CMAKE_SYSTEM_PROCESSOR MATCHES "^(x86_64|AMD64|aarch64|arm64|ARM64)$" OR CMAKE_OSX_ARCHITECTURES MATCHES "x86_64|arm64")
    set(WITH_VM_DEFAULT ON)
endif()

option(WITH_VM "Whether to build the MintaVM virtual machine" ${WITH_VM_DEFAULT})
option(BUILD_SHARED_LIBS "Build using shared libraries" ON)
if(BUILD_SHARED_LIBS)
    # ensure third-party static libs are built with PIC
    set(CMAKE_POSITION_INDEPENDENT_CODE ON)
endif()
if(ANDROID)
    set(_DOWNLOAD_DEPENDENCIES ON)
else()
    set(_DOWNLOAD_DEPENDENCIES OFF)
endif()
option(DOWNLOAD_DEPENDENCIES "Download & build third-party dependencies" ${_DOWNLOAD_DEPENDENCIES})
option(WITH_SYSTEM_PCRE2 "Link libminta against system installation of pcre2" OFF)

if(MSVC)
    if (CMAKE_INSTALL_PREFIX_INITIALIZED_TO_DEFAULT)
        set (CMAKE_INSTALL_PREFIX "C:/HaxeToolkit/minta" CACHE PATH "default install path" FORCE)
    endif()
endif()
option(FLAT_INSTALL_TREE "Flat install tree" ${MSVC})
if(FLAT_INSTALL_TREE)
    set(CMAKE_INSTALL_BINDIR .)
    set(CMAKE_INSTALL_LIBDIR .)
endif()
# force Unicode over Multi-byte
if(MSVC)
    add_definitions(-DUNICODE -D_UNICODE)
    add_compile_options(/permissive-)
endif()

if (MINGW)
    add_compile_options(-municode)
    add_link_options(-municode)
endif()

list(APPEND CMAKE_MODULE_PATH
    ${CMAKE_CURRENT_SOURCE_DIR}/build-support/cmake
)

set(CMAKE_C_STANDARD 23)
set(CMAKE_C_STANDARD_REQUIRED ON)
if(CMAKE_C_COMPILER_ID STREQUAL "MSVC")
    set(CMAKE_C23_STANDARD_COMPILE_OPTION /std:clatest)
    set(CMAKE_C23_EXTENSION_COMPILE_OPTION /std:clatest)
endif()
include(CheckCSourceCompiles)
check_c_source_compiles("
#if defined(_MSC_VER) && !defined(__clang__)
int main(void) { typeof(0) value = 0; return value; }
#else
int main(void) { void *p = nullptr; return p != nullptr; }
#endif
" HL_HAS_C23)
if(NOT HL_HAS_C23)
    message(FATAL_ERROR "MintaVM and HLC require C23 support (-std=c23, -std=c2x, or /std:clatest).")
endif()
set(CMAKE_CXX_STANDARD 23)
set(CMAKE_CXX_STANDARD_REQUIRED ON)

set(CMAKE_C_VISIBILITY_PRESET hidden)

# put output in "bin"

set(OUTPUT_DIR ${CMAKE_CURRENT_BINARY_DIR}/bin)
set(CMAKE_RUNTIME_OUTPUT_DIRECTORY ${OUTPUT_DIR})
set(CMAKE_LIBRARY_OUTPUT_DIRECTORY ${OUTPUT_DIR})
set(CMAKE_ARCHIVE_OUTPUT_DIRECTORY ${OUTPUT_DIR})

# avoid the extra "Debug", "Release" directories
foreach( OUTPUTCONFIG ${CMAKE_CONFIGURATION_TYPES} )
    string( TOUPPER ${OUTPUTCONFIG} OUTPUTCONFIG )
    set( CMAKE_RUNTIME_OUTPUT_DIRECTORY_${OUTPUTCONFIG} ${OUTPUT_DIR} )
    set( CMAKE_LIBRARY_OUTPUT_DIRECTORY_${OUTPUTCONFIG} ${OUTPUT_DIR} )
    set( CMAKE_ARCHIVE_OUTPUT_DIRECTORY_${OUTPUTCONFIG} ${OUTPUT_DIR} )
endforeach()

include(build-support/cmake/NativeAllocator.cmake)

include(build-support/cmake/Runtime.cmake)

include(build-support/cmake/libhl_compat.cmake)
add_subdirectory(build-support/cmake/archive-sources)

include(build-support/cmake/Updater.cmake)

include(build-support/cmake/VM.cmake)

include(build-support/cmake/Packaging.cmake)

add_subdirectory(libs)

include(build-support/cmake/Tests.cmake)
