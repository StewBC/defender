cmake_minimum_required(VERSION 3.16)
project(Defender LANGUAGES C)

file(GLOB SOURCES CONFIGURE_DEPENDS
    src/game/*.c src/mac68k/*.c src/mac68k/fused/*.c src/raster/*.c)
add_application(Defender CREATOR SWDF FILES ${SOURCES}
    src/mac68k/defender.r src/mac68k/version.r build/art.r build/mac22/audio.r build/terrain.r)

set(CPU -m68030 -msoft-float)
target_include_directories(Defender PRIVATE src build)
target_compile_options(Defender PRIVATE -std=c99 -O2 -Wall -Wextra ${CPU} -mno-strict-align -ffunction-sections)
target_link_options(Defender PRIVATE ${CPU} -Wl,--gc-sections -Wl,--mac-strip-macsbug -Wl,-Map=Defender.map)
