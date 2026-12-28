# Build in this directory. All external tools can be selected on the command line.
TOOLCHAIN ?= $(lastword $(sort $(wildcard $(HOME)/.vscode/extensions/bartmanabyss.amiga-debug-*/bin/darwin)))
VASM ?= $(if $(TOOLCHAIN),$(TOOLCHAIN)/)vasmm68k_mot
PYTHON ?= /usr/bin/python3
COCOA ?= ../defender-OSX/defender
ASMFLAGS = -m68000 -Fhunkexe -kick1hunks -nosym -opt-allbra -quiet
ASSEMBLY = $(wildcard src/*.s src/*.i)
ART = $(addprefix $(COCOA)/,sprites.plist sprites.png font.png logo.png wessels.png WCWessels.m)
SOUND = $(COCOA)/sounds.plist $(wildcard $(COCOA)/*.mp4)
ASSETS = build/art.i build/art.bin build/audio.i build/audio.bin build/terrain.i build/terrain.bin

.PHONY: all package clean
all: build/Defender

build:
	mkdir -p $@

# Each generator writes a binary and its include. If either is missing,
# regenerate both with one invocation even on older parallel GNU Make.
build/art.i: tools/art.py $(ART) $(if $(wildcard build/art.bin),,force) | build
	"$(PYTHON)" $< "$(COCOA)" build

build/audio.i: tools/sounds.py $(SOUND) $(if $(wildcard build/audio.bin),,force) | build
	"$(PYTHON)" $< "$(COCOA)" build

build/terrain.i: tools/terrain.py $(if $(wildcard build/terrain.bin),,force) | build
	"$(PYTHON)" $< build

.PHONY: force
force:

build/%.bin: build/%.i
	@test -s "$@"

build/Defender: Makefile $(ASSEMBLY) $(ASSETS)
	"$(VASM)" $(ASMFLAGS) -L build/Defender.lst -o $@ src/main.s

build/boot.bin: src/boot.s | build
	"$(VASM)" -m68000 -Fbin -quiet -o $@ $<

package: build/Defender build/boot.bin README.md tools/package.py tools/icon.py
	"$(PYTHON)" tools/package.py "$(COCOA)" build

clean:
	rm -f $(ASSETS) build/boot.bin build/Defender build/Defender.lst
