if(BUILD_TESTING)

    include(build-support/cmake/Benchmarks.cmake)

    if(WITH_VM)
        add_executable(jit_args_test
            tests/jit_args_test.c
            src/bytecode/code.c
            ${HL_JIT_SOURCES}
        )
        target_include_directories(jit_args_test PRIVATE src/internal)
        target_link_libraries(jit_args_test libminta)

        if(MSVC AND CMAKE_SYSTEM_PROCESSOR MATCHES "^(AMD64|amd64|x86_64)$")
            enable_language(ASM_MASM)
            add_library(jit_xmm_probe OBJECT tests/jit_xmm_probe.asm)
            set_target_properties(jit_xmm_probe PROPERTIES COMPILE_OPTIONS "")
            target_sources(jit_args_test PRIVATE $<TARGET_OBJECTS:jit_xmm_probe>)
            target_compile_definitions(jit_args_test PRIVATE JIT_XMM_PROBE)
        endif()

        add_test(NAME jit_arguments COMMAND jit_args_test)

        add_executable(jit_alloc_test
            tests/jit_alloc_test.c
            src/bytecode/code.c
            ${HL_JIT_SOURCES}
        )
        target_include_directories(jit_alloc_test PRIVATE src/internal)
        target_link_libraries(jit_alloc_test libminta)
        add_test(NAME jit_allocations COMMAND jit_alloc_test)

        add_executable(jit_dynfield_test
            tests/jit_dynfield_test.c
            src/bytecode/code.c
            ${HL_JIT_SOURCES}
        )
        target_include_directories(jit_dynfield_test PRIVATE src/internal)
        target_link_libraries(jit_dynfield_test libminta)
        add_test(NAME jit_dynamic_fields COMMAND jit_dynfield_test)
    endif()

    add_executable(update_test
        tests/update_test.c
        ${UPDATER_SOURCES}
    )
    target_include_directories(update_test PRIVATE src/updater)
    target_link_libraries(update_test update_archive)
    if(WIN32)
        target_link_libraries(update_test winhttp)
    elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux" OR APPLE)
        find_package(CURL REQUIRED)
        target_link_libraries(update_test CURL::libcurl)
    endif()
    add_test(NAME updater_core COMMAND update_test)
    add_executable(update_http_test
        tests/update_http_test.c
        src/updater/update_util.c
        src/updater/update_core.c
        src/updater/update_sha256.c
    )
    target_include_directories(update_http_test PRIVATE src/updater)
    target_link_libraries(update_http_test update_archive)
    if(WIN32)
        target_link_libraries(update_http_test winhttp)
    elseif(CMAKE_SYSTEM_NAME STREQUAL "Linux" OR APPLE)
        target_link_libraries(update_http_test CURL::libcurl)
    endif()
    add_test(NAME updater_download_progress COMMAND update_http_test)
    add_executable(bael_test_runner
        tests/bael_runner.c
        src/updater/update.c
        src/updater/bael_update.c
        src/updater/update_util.c
        src/updater/update_core.c
        src/updater/update_sha256.c
    )
    target_include_directories(bael_test_runner PRIVATE src/updater)
    target_link_libraries(bael_test_runner update_archive)
    if(MINGW)
        target_link_options(bael_test_runner PRIVATE -municode)
    endif()
    find_package(Python3 COMPONENTS Interpreter QUIET)
    if(Python3_Interpreter_FOUND)
        add_test(NAME bael_lifecycle COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/tests/bael_test.py $<TARGET_FILE:bael_test_runner> $<BOOL:${MINGW}>)
        add_test(NAME updater_package COMMAND ${Python3_EXECUTABLE} ${CMAKE_SOURCE_DIR}/tests/update_package_test.py)
        if(WITH_VM)
            add_test(NAME jit_stack_alloc_bytecode COMMAND ${Python3_EXECUTABLE}
                ${CMAKE_SOURCE_DIR}/tests/stack_alloc_bytecode_test.py $<TARGET_FILE:minta>)
            set_tests_properties(jit_stack_alloc_bytecode PROPERTIES TIMEOUT 90)
        endif()
    endif()

    find_program(
        HAXE_COMPILER
        haxe
    )

    if(WIN32 AND CMAKE_SIZEOF_VOID_P EQUAL 8 AND WITH_VM AND Python3_Interpreter_FOUND AND HAXE_COMPILER)
        add_test(NAME jit_lazy COMMAND ${Python3_EXECUTABLE}
            ${CMAKE_SOURCE_DIR}/tests/lazy_jit_test.py $<TARGET_FILE:minta>
            --haxe ${HAXE_COMPILER} --runs 3)
        set_tests_properties(jit_lazy PROPERTIES TIMEOUT 180)
    endif()

    if(WITH_VM AND HAXE_COMPILER AND "src/jit/x86_64/jit_x86_64.c" IN_LIST HL_JIT_BACKEND)
        set(FLOAT_NEGATION_HL ${CMAKE_CURRENT_BINARY_DIR}/float_negation.hl)
        add_custom_command(OUTPUT ${FLOAT_NEGATION_HL}
            COMMAND ${HAXE_COMPILER} -cp ${CMAKE_SOURCE_DIR}/tests
                -main FloatNegation -D hl-ver=1.15.0 -hl ${FLOAT_NEGATION_HL}
            DEPENDS tests/FloatNegation.hx
            VERBATIM)
        add_custom_target(float_negation_bytecode ALL DEPENDS ${FLOAT_NEGATION_HL})
        add_test(NAME jit_float_negation COMMAND minta ${FLOAT_NEGATION_HL})
        add_test(NAME jit_float_negation_no_avx COMMAND minta ${FLOAT_NEGATION_HL})
        set_tests_properties(jit_float_negation_no_avx PROPERTIES ENVIRONMENT "HL_JIT_NO_AVX=1")
    endif()

    if(WITH_VM AND HAXE_COMPILER)
        set(GC_STRESS_HL ${CMAKE_CURRENT_BINARY_DIR}/gc_stress.hl)
        add_custom_command(OUTPUT ${GC_STRESS_HL}
            COMMAND ${HAXE_COMPILER} -cp ${CMAKE_SOURCE_DIR}/tests
                -main GcStress -D hl-ver=1.16.0 -hl ${GC_STRESS_HL}
            DEPENDS tests/GcStress.hx
            VERBATIM)
        add_custom_target(gc_stress_bytecode ALL DEPENDS ${GC_STRESS_HL})
        add_test(NAME gc_concurrent_barriers COMMAND minta ${GC_STRESS_HL} 4 3 300)
        set_tests_properties(gc_concurrent_barriers PROPERTIES
            ENVIRONMENT "HL_GC_CONCURRENT=1;HL_GC_THREADS=4;HL_GC_VERIFY=1"
            FAIL_REGULAR_EXPRESSION "GC-VERIFY;ERROR;FAILED"
            PASS_REGULAR_EXPRESSION "OK [0-9]+ operations"
            TIMEOUT 90)
    endif()

    if(WIN32 AND CMAKE_SIZEOF_VOID_P EQUAL 8 AND WITH_VM AND HAXE_COMPILER)
        set(JIT_THROW_HL ${CMAKE_CURRENT_BINARY_DIR}/jit_throw.hl)
        add_custom_command(OUTPUT ${JIT_THROW_HL}
            COMMAND ${HAXE_COMPILER} -cp ${CMAKE_CURRENT_SOURCE_DIR}/tests
                -main JitThrow -D hl-ver=1.15.0 -hl ${JIT_THROW_HL}
            DEPENDS tests/JitThrow.hx
            VERBATIM)
        add_custom_target(jit_throw_bytecode ALL DEPENDS ${JIT_THROW_HL})
        add_test(NAME jit_throw_eager COMMAND minta --eager-jit ${JIT_THROW_HL})
        add_test(NAME jit_throw_lazy COMMAND minta --lazy-jit ${JIT_THROW_HL})
    endif()

    if(CMAKE_SIZEOF_VOID_P EQUAL 4)
        SET(HAXE_HL_FLAGS -D hl-legacy32)
    endif()

    if(MINGW)
        set(HLC_LIBRARIES dbghelp)
    endif()

    #####################
    # hello.hl

    add_custom_command(OUTPUT ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello.hl
        COMMAND ${HAXE_COMPILER}
            ${HAXE_HL_FLAGS}
            -hl ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello.hl
            -cp ${CMAKE_SOURCE_DIR}/tests -main HelloWorld
    )
    add_custom_target(hello.hl ALL
        DEPENDS ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello.hl
    )

    #####################
    # threads.hl

    add_custom_command(OUTPUT ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads.hl
        COMMAND ${HAXE_COMPILER}
            ${HAXE_HL_FLAGS}
            -hl ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads.hl
            -cp ${CMAKE_SOURCE_DIR}/tests -main Threads
    )
    add_custom_target(threads.hl ALL
        DEPENDS ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads.hl
    )

    #####################
    # uvsample.hl

    if(WITH_UV)
        add_custom_command(OUTPUT ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample.hl
            COMMAND ${HAXE_COMPILER}
                ${HAXE_HL_FLAGS}
                -hl ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample.hl
                -cp ${CMAKE_SOURCE_DIR}/examples/uv -main UVSample
        )
        add_custom_target(uvsample.hl ALL
            DEPENDS ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample.hl
        )
    endif()

    #####################
    # hello.c

    add_custom_command(OUTPUT ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello/hello.c
        COMMAND ${HAXE_COMPILER} -D no-compilation
            -hl ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello/hello.c
            -cp ${CMAKE_SOURCE_DIR}/tests -main HelloWorld
    )
    add_executable(hello
        ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello/hello.c
    )
    set_target_properties(hello
        PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello
    )
    target_include_directories(hello
        PRIVATE ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello
    )
    target_link_libraries(hello
        libminta
        ${HLC_LIBRARIES}
    )

    #####################
    # threads.c

    add_custom_command(OUTPUT ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads/threads.c
        COMMAND ${HAXE_COMPILER} -D no-compilation
            -hl ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads/threads.c
            -cp ${CMAKE_SOURCE_DIR}/tests -main Threads
    )
    add_executable(threads
        ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads/threads.c
    )
    set_target_properties(threads
        PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads
    )
    target_include_directories(threads
        PRIVATE ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads
    )
    target_link_libraries(threads
        libminta
        ${HLC_LIBRARIES}
    )

    #####################
    # uvsample.c

    if(WITH_UV)
        add_custom_command(OUTPUT ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample/uvsample.c
            COMMAND ${HAXE_COMPILER}
                -hl ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample/uvsample.c
                -cp ${CMAKE_SOURCE_DIR}/examples/uv -main UVSample
        )
        add_executable(uvsample
            ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample/uvsample.c
        )
        set_target_properties(uvsample
            PROPERTIES
            RUNTIME_OUTPUT_DIRECTORY ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample
        )
        target_include_directories(uvsample
            PRIVATE ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample
        )
        target_link_libraries(uvsample
            libminta
            uv.hdll
            ${HLC_LIBRARIES}
        )
    endif()

    #####################
    # header_macro_clashes.c

    add_executable(header_macro_clashes
        ${CMAKE_SOURCE_DIR}/tests/header_macro_clashes/header_macro_clashes.c
    )
    set_target_properties(header_macro_clashes
        PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/
    )
    target_link_libraries(header_macro_clashes
        libminta
        ${HLC_LIBRARIES}
    )

    #####################
    # Tests
    if (WITH_VM)
        add_test(NAME version
            COMMAND minta --version
        )
        set_tests_properties(version
            PROPERTIES
            PASS_REGULAR_EXPRESSION "${HL_VERSION}"
        )

        add_test(NAME hello.hl
            COMMAND minta ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/hello.hl
        )
        add_test(NAME threads.hl
            COMMAND minta ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/threads.hl
        )
        if(WITH_UV)
            add_test(NAME uvsample.hl
                COMMAND minta ${CMAKE_RUNTIME_OUTPUT_DIRECTORY}/test/uvsample.hl 6001
            )
        endif()
    endif()

    add_test(NAME hello
        COMMAND hello
    )
    add_test(NAME threads
        COMMAND threads
    )
    if(WITH_UV)
        add_test(NAME uvsample
            COMMAND uvsample 6002
        )
    endif()
endif()
