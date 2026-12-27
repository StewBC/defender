COCOA ?= ../defender-OSX/defender
R68 ?= $(HOME)/Develop/github/external/Retro68-build/toolchain
TOOLCHAIN = $(R68)/m68k-apple-macos/cmake/retro68.toolchain.cmake
CFLAGS ?= -O2 -g
COMPILE = $(CC) $(CPPFLAGS) -Isrc -Ibuild $(CFLAGS) -std=c99 -ffp-contract=off -Wall -Wextra -Wpedantic

.PHONY: all dist assets terrain clean FORCE
all: dist

dist: terrain
	cmake -S . -B build/release -DCMAKE_TOOLCHAIN_FILE="$(TOOLCHAIN)"
	cmake --build build/release --parallel
	mkdir -p build/dist
	cp build/release/Defender.dsk build/release/Defender.bin build/dist/
	ditto --rsrc build/release/Defender.APPL build/dist/Defender.APPL

build/sprites.inc: FORCE
	python3 tools/sprites.py "$(COCOA)" build/assets $@

assets: build/sprites.inc
	python3 tools/art.py "$(COCOA)" build
	python3 tools/sounds.py "$(COCOA)" build

# Bake both landscape projections with the game's scan converter on the host.
TERRAIN_SOURCES = tools/terrain.c src/game/background.c src/game/effects.c src/game/globals.c \
                  src/game/sprites.c src/game/textout.c src/raster/raster.c
build/terrain-tool: $(TERRAIN_SOURCES) build/sprites.inc $(wildcard src/*/*.h)
	$(COMPILE) $(TERRAIN_SOURCES) -o $@ -lm

terrain: assets build/terrain-tool
	build/terrain-tool build/art.bin build/terrain.bin
	python3 tools/terrain.py build/terrain.bin build/terrain.r

clean:
	rm -rf build

-include tests/tests.mk
