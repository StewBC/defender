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
	PATH="$(R68)/bin:$$PATH" python3 tools/distribute.py

build/sprites.inc: FORCE
	python3 tools/sprites.py "$(COCOA)" build/assets $@

assets: build/sprites.inc
	python3 tools/art.py "$(COCOA)" build
	python3 tools/sounds.py "$(COCOA)" build/mac22

# Trigonometry and polygon scan conversion are host-only work.
build/terrain-tool: tools/terrain.c src/game/ridge.h src/game/globals.h src/game/fixed.h src/raster/terrain.h
	mkdir -p build
	$(COMPILE) tools/terrain.c -o $@ -lm

terrain: assets build/terrain-tool
	build/terrain-tool build/terrain.bin build/ground.inc
	python3 tools/terrain.py build/terrain.bin build/terrain.r build/shards.inc

clean:
	rm -rf build

-include tests/tests.mk
