function(add_updater_zlibng)
    set(_zlibng_source_dir "${CMAKE_CURRENT_SOURCE_DIR}/third_party/zlib-ng")
    set(BUILD_SHARED_LIBS OFF)
    set(BUILD_TESTING OFF)
    set(INSTALL_UTILS OFF)
    set(ZLIB_ALIASES OFF)
    set(ZLIB_COMPAT ON)
    set(WITH_ALL_FALLBACKS OFF)
    set(WITH_BENCHMARKS OFF)
    set(WITH_BENCHMARK_APPS OFF)
    set(WITH_FUZZERS OFF)
    set(WITH_GTEST OFF)
    set(WITH_NATIVE_INSTRUCTIONS OFF)
    set(WITH_OPTIM ON)
    set(WITH_RUNTIME_CPU_DETECTION ON)
    add_subdirectory("${_zlibng_source_dir}" ${CMAKE_CURRENT_BINARY_DIR}/zlib-ng EXCLUDE_FROM_ALL)
endfunction()
add_updater_zlibng()

set(_minizipng_source_dir "${CMAKE_CURRENT_SOURCE_DIR}/third_party/minizip-ng")

set(UPDATER_SOURCES
    src/updater/update.c
    src/updater/update_core.c
    src/updater/update_http.c
    src/updater/update_sha256.c
    src/updater/update_util.c
    src/updater/bael_update.c
)

set(UPDATE_ARCHIVE_SOURCES
    third_party/minizip-ng/mz_crypt.c
    third_party/minizip-ng/mz_os.c
    third_party/minizip-ng/mz_strm.c
    third_party/minizip-ng/mz_strm_buf.c
    third_party/minizip-ng/mz_strm_mem.c
    third_party/minizip-ng/mz_strm_split.c
    third_party/minizip-ng/mz_strm_zlib.c
    third_party/minizip-ng/mz_zip.c
    third_party/minizip-ng/mz_zip_rw.c
)
if(WIN32)
    list(APPEND UPDATE_ARCHIVE_SOURCES third_party/minizip-ng/mz_os_win32.c third_party/minizip-ng/mz_strm_os_win32.c)
else()
    list(APPEND UPDATE_ARCHIVE_SOURCES third_party/minizip-ng/mz_os_posix.c third_party/minizip-ng/mz_strm_os_posix.c)
endif()
add_library(update_archive STATIC ${UPDATE_ARCHIVE_SOURCES})
target_include_directories(update_archive PUBLIC "${_minizipng_source_dir}" src/updater include)
target_link_libraries(update_archive PUBLIC zlib-ng::zlibstatic)
