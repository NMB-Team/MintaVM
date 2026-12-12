add_executable(gc_bench benchmarks/gc.c)
target_link_libraries(gc_bench libminta)

add_executable(dynobj_bench benchmarks/dynobj.c)
target_link_libraries(dynobj_bench libminta)
add_test(NAME dynobj COMMAND dynobj_bench --test)

add_executable(maps_bench benchmarks/maps.c)
target_link_libraries(maps_bench libminta)
add_test(NAME maps COMMAND maps_bench --test)

if(MINGW)
    target_link_options(gc_bench PRIVATE -mno-unicode)
    target_link_options(dynobj_bench PRIVATE -mno-unicode)
    target_link_options(maps_bench PRIVATE -mno-unicode)
endif()
