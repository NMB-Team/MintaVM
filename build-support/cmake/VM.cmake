if (WITH_VM)
    if((CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64|ARM64" AND NOT CMAKE_OSX_ARCHITECTURES MATCHES "x86_64") OR CMAKE_OSX_ARCHITECTURES MATCHES "arm64")
        set(HL_JIT_BACKEND src/jit/aarch64/jit_aarch64.c src/jit/aarch64/jit_aarch64_emit.c)
    else()
        set(HL_JIT_BACKEND src/jit/x86_64/jit_x86_64.c)
    endif()

    set(HL_JIT_SOURCES
        src/jit/jit.c
        src/jit/jit_emit.c
        src/jit/jit_regs.c
        ${HL_JIT_BACKEND}
        src/debug/jit_dump.c
    )

    add_executable(minta
        src/bytecode/code.c
        ${HL_JIT_SOURCES}
        src/cli/main.c
        ${UPDATER_SOURCES}
        src/vm/module.c
        src/vm/reload.c
        src/debug/debugger.c
        src/profile/profile.c
    )
    # flat package: minta may be copied to <prefix>/bin with libs in <prefix>/lib
    if(FLAT_INSTALL_TREE)
        set(HL_RPATH_LIBDIR lib)
    else()
        set(HL_RPATH_LIBDIR ${CMAKE_INSTALL_LIBDIR})
    endif()
    if(APPLE)
        set_target_properties(minta PROPERTIES
            INSTALL_RPATH "@executable_path;@executable_path/../${HL_RPATH_LIBDIR}"
        )
    elseif (UNIX)
        set_target_properties(minta PROPERTIES
            INSTALL_RPATH "$ORIGIN;$ORIGIN/../${HL_RPATH_LIBDIR}"
        )
    endif()

    target_include_directories(minta PRIVATE src/internal)
    target_link_libraries(minta libminta update_archive)
    if(TARGET minta_libhl_compat)
        add_dependencies(minta minta_libhl_compat)
    endif()
    target_compile_definitions(minta PRIVATE
        HL_COMMIT_SHA="${HL_COMMIT_SHA}"
        HL_COMMIT_NAME="${HL_COMMIT_NAME_ESCAPED}"
        HL_COMMIT_DATE="${HL_COMMIT_DATE}"
    )

    if (WIN32)
        target_link_libraries(minta user32 winhttp)
    elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux" OR APPLE)
        find_package(CURL REQUIRED)
        target_link_libraries(minta CURL::libcurl)
    endif()
endif()
