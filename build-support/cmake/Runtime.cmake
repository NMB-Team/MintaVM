set(pcre_srcs
    third_party/pcre/pcre2_auto_possess.c
    third_party/pcre/pcre2_chartables.c
    third_party/pcre/pcre2_chkdint.c
    third_party/pcre/pcre2_compile.c
    third_party/pcre/pcre2_compile_cgroup.c
    third_party/pcre/pcre2_compile_class.c
    third_party/pcre/pcre2_config.c
    third_party/pcre/pcre2_context.c
    third_party/pcre/pcre2_convert.c
    third_party/pcre/pcre2_dfa_match.c
    third_party/pcre/pcre2_error.c
    third_party/pcre/pcre2_extuni.c
    third_party/pcre/pcre2_find_bracket.c
    third_party/pcre/pcre2_jit_compile.c
    third_party/pcre/pcre2_maketables.c
    third_party/pcre/pcre2_match.c
    third_party/pcre/pcre2_match_data.c
    third_party/pcre/pcre2_match_next.c
    third_party/pcre/pcre2_newline.c
    third_party/pcre/pcre2_ord2utf.c
    third_party/pcre/pcre2_pattern_info.c
    third_party/pcre/pcre2_script_run.c
    third_party/pcre/pcre2_serialize.c
    third_party/pcre/pcre2_string_utils.c
    third_party/pcre/pcre2_study.c
    third_party/pcre/pcre2_substitute.c
    third_party/pcre/pcre2_substring.c
    third_party/pcre/pcre2_tables.c
    third_party/pcre/pcre2_ucd.c
    third_party/pcre/pcre2_valid_utf.c
    third_party/pcre/pcre2_xclass.c
)

set(std_srcs
    src/runtime/array.c
    src/runtime/buffer.c
    src/runtime/bytes.c
    src/runtime/cast.c
    src/runtime/date.c
    src/runtime/debug.c
    src/runtime/error.c
    src/runtime/file.c
    src/runtime/fun.c
    src/runtime/maps.c
    src/runtime/math.c
    src/runtime/obj.c
    src/runtime/random.c
    src/runtime/regexp.c
    src/runtime/socket.c
    src/runtime/string.c
    src/runtime/sys.c
    src/runtime/track.c
    src/runtime/types.c
    src/runtime/ucs2.c
    src/runtime/thread.c
    src/runtime/process.c
)

if(CMAKE_SYSTEM_NAME MATCHES "Darwin")
    list(APPEND std_srcs
        third_party/mdbg/mdbg.c
        third_party/mdbg/mach_excServer.c
        third_party/mdbg/mach_excUser.c
    )
endif()

if(ANDROID)
    list(APPEND std_srcs
        src/runtime/sys_android.c
    )
endif()

if(IOS_PLATFORM)
    list(APPEND std_srcs
        src/runtime/sys_ios.m
    )
endif()

add_library(libminta
    src/gc/gc.c
    src/profile/trace.c
    ${std_srcs}
)

target_include_directories(libminta
    PUBLIC include
    PRIVATE src/internal
)

# C23 / C++23 are required for features such as unicode strings
target_compile_features(libminta PUBLIC cxx_std_23 c_std_23)

set(public_headers
    include/hl.h
    include/hl_ffi.h
    include/hlc.h
)

set_target_properties(libminta
    PROPERTIES
    PUBLIC_HEADER "${public_headers}"
)

if(MSVC)
    set_target_properties(libminta
        PROPERTIES
        OUTPUT_NAME libminta
    )
else()
    set_target_properties(libminta
        PROPERTIES
        OUTPUT_NAME minta
    )
endif()

set_target_properties(libminta
    PROPERTIES
    VERSION ${HL_VERSION}
    SOVERSION ${HL_VERSION_MAJOR}
    COMPILE_DEFINITIONS "_USRDLL;LIBMINTA_EXPORTS;PCRE2_CODE_UNIT_WIDTH=16"
)

if(MINTA_USE_MIMALLOC)
    target_compile_definitions(libminta PRIVATE MINTA_USE_MIMALLOC)
    target_link_libraries(libminta mimalloc-static)
endif()

if(WITH_SYSTEM_PCRE2)
    target_link_libraries(libminta pcre2-16)
else()
    target_sources(libminta PRIVATE ${pcre_srcs})
    target_include_directories(libminta PRIVATE third_party/pcre)
    target_compile_definitions(libminta PRIVATE HAVE_CONFIG_H PCRE2_STATIC)
endif()

if(APPLE)
    target_include_directories(libminta PRIVATE third_party)
endif()

if(UNIX AND NOT APPLE)
    # Keep frame pointers for JIT stack walking in the VM and native modules.
    target_compile_options(libminta PUBLIC -fno-omit-frame-pointer)
endif()

if(WIN32)
    target_link_libraries(libminta ws2_32 user32 winmm)
else()
    target_link_libraries(libminta m ${CMAKE_DL_LIBS})

    if(ANDROID)
        target_link_libraries(libminta log)
    else()
        target_link_libraries(libminta pthread)
    endif()
endif()
