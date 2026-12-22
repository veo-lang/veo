option(
    VEO_ENABLE_PARSER_TESTS
    "Build a lot of C++-written tests for parser"
    OFF
)

if(VEO_ENABLE_PARSER_TESTS)
    message(STATUS "Parser tests are enabled")
    add_subdirectory(parser)
else()
    message(STATUS "Parser tests are disabled")
endif()

add_subdirectory(sema)
