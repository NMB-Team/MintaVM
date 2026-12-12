add_library(mysql.hdll
    mysql.c
    my_api.c
    my_proto.c
    sha1.c
    socket.c
)

set_as_hdll(mysql)

target_link_libraries(mysql.hdll libminta)

if(WIN32)
    target_link_libraries(mysql.hdll ws2_32)
else()
    target_link_libraries(mysql.hdll m)
endif()

install(TARGETS mysql.hdll DESTINATION ${HDLL_DESTINATION})
