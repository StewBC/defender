COCOA ?= ../defender-OSX/defender
PYTHON ?= /usr/bin/python3
CFLAGS ?= -O2 -g
COMPILE = $(CC) $(CPPFLAGS) -Isrc -Ibuild $(CFLAGS) -std=c99 -Wall -Wextra -Wpedantic -ffp-contract=off
GAME = $(patsubst src/%.c,build/%.o,$(wildcard src/game/*.c))

.PHONY: all assets configure clean FORCE
all: configure
	cmake --build --preset archie

configure:
	env -u CFLAGS cmake --preset archie -DCOCOA="$(abspath $(COCOA))" -DPYTHON="$(PYTHON)"

assets: build/sprites.inc
build/sprites.inc: FORCE
	$(PYTHON) tools/sprites.py "$(COCOA)" build/assets $@

build/game/sprites.o: build/sprites.inc
build/game/%.o: src/game/%.c
	@mkdir -p $(@D)
	$(COMPILE) -MMD -MP -c $< -o $@

-include $(GAME:.o=.d)
-include tests/tests.mk

clean:
	rm -rf build/game build/arm build/assets
	rm -f build/sprites.inc build/art build/sound build/test-*
	rm -f build/release/Defender-HostFS.zip build/release/Defender-RISCOS.zip build/release/Defender-Archie.adf

build/art: FORCE
	$(PYTHON) tools/art.py "$(COCOA)" $@

build/sound: FORCE
	$(PYTHON) tools/sounds.py "$(COCOA)" $@

assets: build/art build/sound

.PHONY: package
package: all
	$(PYTHON) tools/package.py "$(COCOA)"
