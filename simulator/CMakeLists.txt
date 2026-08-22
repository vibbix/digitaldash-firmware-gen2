cmake_minimum_required(VERSION 3.16)
project(digitaldash_simulator C CXX)

set(CMAKE_C_STANDARD 11)
set(CMAKE_CXX_STANDARD 17)

find_package(SDL2 REQUIRED)

include_directories(
    ${PROJECT_SOURCE_DIR}/..
    ${PROJECT_SOURCE_DIR}/../lvgl
    ${PROJECT_SOURCE_DIR}/../ui
    ${PROJECT_SOURCE_DIR}/../Core/Inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_pid/src
    ${PROJECT_SOURCE_DIR}/../lib/lib_digital_dash/inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_digitaldash_config/inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_unit_conversion/inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_vehicle_data/inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_obdii/inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_can_bus_sniffer/inc
    ${PROJECT_SOURCE_DIR}/../lib/lib_ke_protocol/inc
    ${SDL2_INCLUDE_DIRS}
)

add_compile_definitions(
    LV_CONF_INCLUDE_SIMPLE=1
    LV_LVGL_H_INCLUDE_SIMPLE=1
    LV_USE_SDL=1
    LV_USE_NEMA_GFX=0
    USE_KE_CONF=1
    FORD_FOCUS_STRS_2013_2018=1
)

file(GLOB_RECURSE LVGL_SOURCES "${PROJECT_SOURCE_DIR}/../lvgl/src/*.c")
list(FILTER LVGL_SOURCES EXCLUDE REGEX ".*/lvgl/src/drivers/display/.*")
list(FILTER LVGL_SOURCES EXCLUDE REGEX ".*/lvgl/src/draw/nema_gfx/.*")

file(GLOB_RECURSE UI_SOURCES "${PROJECT_SOURCE_DIR}/../ui/*.c")
file(GLOB_RECURSE LIB_SOURCES 
    "${PROJECT_SOURCE_DIR}/../lib/lib_pid/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_unit_conversion/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_digitaldash_config/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_vehicle_data/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_digital_dash/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_obdii/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_can_bus_sniffer/src/*.c"
    "${PROJECT_SOURCE_DIR}/../lib/lib_ke_protocol/src/*.c"
)

add_executable(digitaldash_sim
    main.c
    ${PROJECT_SOURCE_DIR}/../Core/Src/cJSON.c
    ${LVGL_SOURCES}
    ${UI_SOURCES}
    ${LIB_SOURCES}
)

target_link_libraries(digitaldash_sim
    ${SDL2_LIBRARIES}
    m
    pthread
)
