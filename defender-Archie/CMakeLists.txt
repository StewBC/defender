cmake_minimum_required(VERSION 3.21)
project(Defender LANGUAGES C ASM)
set(COCOA "${CMAKE_SOURCE_DIR}/../defender-OSX/defender" CACHE PATH "Cocoa game assets")
set(PYTHON "/usr/bin/python3" CACHE STRING "Host Python with Pillow")
set(out "${CMAKE_BINARY_DIR}")
add_custom_target(metadata
    COMMAND "${PYTHON}" "${CMAKE_SOURCE_DIR}/tools/sprites.py" "${COCOA}" "${out}/assets" "${out}/sprites.inc"
    BYPRODUCTS "${out}/sprites.inc" VERBATIM)
file(GLOB game CONFIGURE_DEPENDS src/game/*.c)
function(archie_image name)
    add_executable(${name}.elf EXCLUDE_FROM_ALL ${game} src/archie/transfer.S src/archie/pursuit.S ${ARGN})
    add_dependencies(${name}.elf metadata)
    target_compile_options(${name}.elf PRIVATE $<$<COMPILE_LANGUAGE:C>:-std=c99;-O2;-ffp-contract=off>)
    target_include_directories(${name}.elf PRIVATE src "${out}")
    target_include_directories(${name}.elf SYSTEM PRIVATE "${ARCHIESDK_ROOT}/SDK/include")
    target_link_directories(${name}.elf PRIVATE "${ARCHIESDK_LIBRARY_DIR}")
    target_link_libraries(${name}.elf PRIVATE OSLib32 m)
    target_link_options(${name}.elf PRIVATE "-Wl,-Map=${out}/${name}.map")
    add_custom_command(OUTPUT "${out}/${name},ff8"
        COMMAND "${ARCHIESDK_OBJCOPY}" -O binary "$<TARGET_FILE:${name}.elf>" "${out}/${name},ff8"
        DEPENDS ${name}.elf VERBATIM)
    add_custom_target(${name} DEPENDS "${out}/${name},ff8")
endfunction()
if(EXISTS "${CMAKE_SOURCE_DIR}/tests/probe.c")
    archie_image(probe tests/probe.c)
    target_compile_definitions(probe.elf PRIVATE RASTER_GROUND)
endif()

set(platform src/archie/display.c src/archie/audio.c src/archie/storage.c
             src/archie/controls.c src/raster/raster.c)
add_custom_target(media
    COMMAND "${PYTHON}" "${CMAKE_SOURCE_DIR}/tools/art.py" "${COCOA}" "${out}/art"
    COMMAND "${PYTHON}" "${CMAKE_SOURCE_DIR}/tools/sounds.py" "${COCOA}" "${out}/sound"
    BYPRODUCTS "${out}/art" "${out}/sound" VERBATIM)
archie_image(defender src/archie/main.c ${platform})
target_compile_definitions(defender.elf PRIVATE RASTER_GROUND)
add_custom_target(application ALL DEPENDS defender media)
if(EXISTS "${CMAKE_SOURCE_DIR}/tests/wave.h")
    archie_image(profile tests/profile.c ${platform})
    target_compile_definitions(profile.elf PRIVATE RASTER_GROUND PROFILE)
    archie_image(trial src/archie/main.c ${platform})
    target_include_directories(trial.elf PRIVATE tests)
    target_compile_definitions(trial.elf PRIVATE RASTER_GROUND TRIAL)
endif()
