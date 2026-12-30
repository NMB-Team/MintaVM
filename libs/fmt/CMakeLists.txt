set(MINIMP3_INCLUDE_DIR ${INCLUDES_BASE_DIR}/minimp3)
set(MIKKTSPACE_INCLUDE_DIR ${INCLUDES_BASE_DIR}/mikktspace)
set(SPNG_INCLUDE_DIR ${INCLUDES_BASE_DIR}/spng)

add_library(fmt.hdll
    fmt.c
    qoi.c
    sha1.c
    dxt.c
    mikkt.c
    ${MIKKTSPACE_INCLUDE_DIR}/mikktspace.c
)

target_sources(fmt.hdll PRIVATE
    ${SPNG_INCLUDE_DIR}/spng.c)
target_compile_definitions(fmt.hdll PRIVATE SPNG_STATIC)

include(CheckCSourceCompiles)
check_c_source_compiles("\
#if !defined(__x86_64__) && !defined(_M_X64)\n\
#error target clones are only used by libspng on x86-64\n\
#endif\n\
__attribute__((target_clones(\"default,avx2\"))) static int spng_clone_test(int value) { return value; }\n\
int main(void) { return spng_clone_test(0); }\n\
" SPNG_HAS_TARGET_CLONES)
if(SPNG_HAS_TARGET_CLONES)
    set_property(SOURCE "${SPNG_INCLUDE_DIR}/spng.c" APPEND PROPERTY COMPILE_DEFINITIONS SPNG_ENABLE_TARGET_CLONES)
endif()

if (WIN32)
    set(VORBIS_INCLUDE_DIR ${INCLUDES_BASE_DIR}/vorbis)

    target_sources(fmt.hdll PRIVATE
        ${INCLUDES_BASE_DIR}/vorbis/bitrate.c
        ${INCLUDES_BASE_DIR}/vorbis/bitwise.c
        ${INCLUDES_BASE_DIR}/vorbis/block.c
        ${INCLUDES_BASE_DIR}/vorbis/codebook.c
        ${INCLUDES_BASE_DIR}/vorbis/envelope.c
        ${INCLUDES_BASE_DIR}/vorbis/floor0.c
        ${INCLUDES_BASE_DIR}/vorbis/floor1.c
        ${INCLUDES_BASE_DIR}/vorbis/framing.c
        ${INCLUDES_BASE_DIR}/vorbis/info.c
        ${INCLUDES_BASE_DIR}/vorbis/lookup.c
        ${INCLUDES_BASE_DIR}/vorbis/lpc.c
        ${INCLUDES_BASE_DIR}/vorbis/lsp.c
        ${INCLUDES_BASE_DIR}/vorbis/mapping0.c
        ${INCLUDES_BASE_DIR}/vorbis/mdct.c
        ${INCLUDES_BASE_DIR}/vorbis/psy.c
        ${INCLUDES_BASE_DIR}/vorbis/registry.c
        ${INCLUDES_BASE_DIR}/vorbis/res0.c
        ${INCLUDES_BASE_DIR}/vorbis/sharedbook.c
        ${INCLUDES_BASE_DIR}/vorbis/smallft.c
        ${INCLUDES_BASE_DIR}/vorbis/synthesis.c
        ${INCLUDES_BASE_DIR}/vorbis/vorbisfile.c
        ${INCLUDES_BASE_DIR}/vorbis/window.c
    )
endif()

if(WIN32 OR DOWNLOAD_DEPENDENCIES)
    include(ExternalProject)
    set(TurboJPEG_CMAKE_ARGS ${CMAKE_COMMON_DEP_ARGS})
    if(NOT DOWNLOAD_DEPENDENCIES)
        list(APPEND TurboJPEG_CMAKE_ARGS
            -DCMAKE_TOOLCHAIN_FILE=${CMAKE_TOOLCHAIN_FILE}
            -DCMAKE_INSTALL_PREFIX=<INSTALL_DIR>
            -DCMAKE_POSITION_INDEPENDENT_CODE=ON
        )
    endif()
    list(APPEND TurboJPEG_CMAKE_ARGS
        -DCMAKE_C_COMPILER=${CMAKE_C_COMPILER}
        -DCMAKE_INSTALL_LIBDIR=lib
        -DCMAKE_INSTALL_INCLUDEDIR=include
        -DCMAKE_BUILD_TYPE=${CMAKE_BUILD_TYPE}
        -DENABLE_SHARED=OFF
        -DENABLE_STATIC=ON
        -DWITH_TURBOJPEG=ON
        -DWITH_TOOLS=OFF
        -DWITH_TESTS=OFF
    )
    if(WIN32 AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(AMD64|amd64|x86_64|x86|i[3-6]86)$")
        find_program(MINTA_NASM nasm)
        if(NOT MINTA_NASM AND CMAKE_HOST_SYSTEM_PROCESSOR MATCHES "^(AMD64|amd64|x86_64)$")
            include(FetchContent)
            FetchContent_Declare(minta_nasm
                URL https://www.nasm.us/pub/nasm/releasebuilds/3.02/win64/nasm-3.02-win64.zip
                URL_HASH SHA256=161d0bfaff53c2f9e9f3e69fd0672323ebabafd1268976a5cec11be92a19aee7
                SOURCE_SUBDIR _minta_populate_only
            )
            FetchContent_MakeAvailable(minta_nasm)
            find_program(MINTA_NASM nasm HINTS "${minta_nasm_SOURCE_DIR}" "${minta_nasm_SOURCE_DIR}/nasm-3.02" NO_DEFAULT_PATH)
        endif()
        if(NOT MINTA_NASM)
            message(FATAL_ERROR "NASM is required to build the x86 TurboJPEG SIMD extensions.")
        endif()
        list(APPEND TurboJPEG_CMAKE_ARGS -DREQUIRE_SIMD=ON -DCMAKE_ASM_NASM_COMPILER=${MINTA_NASM})
    endif()
    if(MINTA_WINDOWS_LEGACY)
        list(APPEND TurboJPEG_CMAKE_ARGS "-DCMAKE_C_FLAGS=-DWINVER=0x0601 -D_WIN32_WINNT=0x0601")
    endif()
    if(MSVC)
        list(APPEND TurboJPEG_CMAKE_ARGS -DWITH_CRT_DLL=OFF)
        set(TurboJPEG_STATIC_NAME turbojpeg-static.lib)
    else()
        set(TurboJPEG_STATIC_NAME libturbojpeg.a)
    endif()
    ExternalProject_Add(turbojpeg-project
        URL https://github.com/libjpeg-turbo/libjpeg-turbo/releases/download/3.2.2/libjpeg-turbo-3.2.2.tar.gz
        URL_HASH SHA256=6d47c2b56790451c118a7a5d6a905c7a0f0ca51ba7adeaf5321f576d95ed385a
        CMAKE_ARGS ${TurboJPEG_CMAKE_ARGS}
        BUILD_BYPRODUCTS <INSTALL_DIR>/lib/${TurboJPEG_STATIC_NAME}
    )
    ExternalProject_Get_Property(turbojpeg-project INSTALL_DIR SOURCE_DIR)
    add_library(turbojpeg STATIC IMPORTED)
    set_target_properties(turbojpeg PROPERTIES IMPORTED_LOCATION "${INSTALL_DIR}/lib/${TurboJPEG_STATIC_NAME}")
    set(TurboJPEG_INCLUDE_DIRS "${INSTALL_DIR}/include")
    set(TurboJPEG_LIBRARIES turbojpeg)
    add_dependencies(turbojpeg turbojpeg-project)
    install(FILES "${SOURCE_DIR}/LICENSE.md" "${SOURCE_DIR}/README.ijg"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/libjpeg-turbo)
    install(FILES "${SOURCE_DIR}/src/spng/LICENSE" "${SOURCE_DIR}/src/spng/libpng-LICENSE.txt"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/libjpeg-turbo/spng)
    install(FILES "${SOURCE_DIR}/src/spng/zlib/LICENSE"
        DESTINATION ${CMAKE_INSTALL_DATADIR}/licenses/libjpeg-turbo/zlib)
endif()

if(DOWNLOAD_DEPENDENCIES AND NOT WIN32)
    ExternalProject_Add(libogg
        URL https://github.com/xiph/ogg/releases/download/v1.3.6/libogg-1.3.6.tar.gz
        URL_HASH SHA256=83e6704730683d004d20e21b8f7f55dcb3383cdf84c0daedf30bde175f774638
        CMAKE_ARGS
            ${CMAKE_COMMON_DEP_ARGS}
            -DCMAKE_INSTALL_LIBDIR=lib
        # INSTALL_BYPRODUCTS in CMake 3.26+
        BUILD_BYPRODUCTS <INSTALL_DIR>/lib/libogg.a
    )
    ExternalProject_Get_Property(libogg INSTALL_DIR)
    set(OGG_INSTALL_DIR ${INSTALL_DIR})

    set(OGG_LIBRARY ${OGG_INSTALL_DIR}/lib/libogg.a)
    set(OGG_INCLUDE_DIR ${OGG_INSTALL_DIR}/${CMAKE_INSTALL_INCLUDEDIR})

    ExternalProject_Add(libvorbis
        URL https://github.com/xiph/vorbis/releases/download/v1.3.7/libvorbis-1.3.7.tar.xz
        URL_HASH SHA256=b33cc4934322bcbf6efcbacf49e3ca01aadbea4114ec9589d1b1e9d20f72954b
        CMAKE_ARGS
            ${CMAKE_COMMON_DEP_ARGS}
            -DOGG_LIBRARY=${OGG_LIBRARY}
            -DOGG_INCLUDE_DIR=${OGG_INCLUDE_DIR}
            -DCMAKE_INSTALL_LIBDIR=lib
            -DCMAKE_POLICY_VERSION_MINIMUM=3.5 # https://github.com/xiph/vorbis/issues/113
        # INSTALL_BYPRODUCTS in CMake 3.26+
        BUILD_BYPRODUCTS
            <INSTALL_DIR>/lib/libvorbis.a
            <INSTALL_DIR>/lib/libvorbisfile.a
    )
    add_dependencies(libvorbis libogg)
    ExternalProject_Get_Property(libvorbis INSTALL_DIR)
    set(VORBIS_INSTALL_DIR ${INSTALL_DIR})

    add_library(ogg STATIC IMPORTED)
    set_target_properties(ogg PROPERTIES IMPORTED_LOCATION ${OGG_LIBRARY})

    add_library(vorbis STATIC IMPORTED)
    set_target_properties(vorbis PROPERTIES IMPORTED_LOCATION ${VORBIS_INSTALL_DIR}/lib/libvorbis.a)
    add_library(vorbisfile STATIC IMPORTED)
    set_target_properties(vorbisfile PROPERTIES IMPORTED_LOCATION ${VORBIS_INSTALL_DIR}/lib/libvorbisfile.a)

    set(VORBIS_INCLUDE_DIR ${VORBIS_INSTALL_DIR}/${CMAKE_INSTALL_INCLUDEDIR} ${OGG_INCLUDE_DIR})
    set(OGGVORBIS_LIBRARIES vorbisfile vorbis ogg)

    add_dependencies(vorbisfile libvorbis)
    add_dependencies(vorbis libvorbis)
    add_dependencies(ogg libogg)
elseif(NOT WIN32)
    find_package(TurboJPEG QUIET)
    if(NOT TurboJPEG_FOUND)
        pkg_check_modules(TurboJPEG REQUIRED libjpeg)
    endif()

    find_package(OggVorbis QUIET)
    if(NOT OGGVORBIS_FOUND)
        pkg_check_modules(OGGVORBIS REQUIRED vorbis vorbisenc vorbisfile)
    endif()
endif()

set_as_hdll(fmt)

target_include_directories(fmt.hdll
    PRIVATE
    ${SPNG_INCLUDE_DIR}
    ${TurboJPEG_INCLUDE_DIRS}
    ${VORBIS_INCLUDE_DIR}
    ${MINIMP3_INCLUDE_DIR}
    ${MIKKTSPACE_INCLUDE_DIR}
)

target_link_libraries(fmt.hdll
    libminta
    zlib-ng::zlibstatic
    ${TurboJPEG_LIBRARIES}
    ${OGGVORBIS_LIBRARIES}
)

install(
    TARGETS
        fmt.hdll
    DESTINATION ${HDLL_DESTINATION}
)
