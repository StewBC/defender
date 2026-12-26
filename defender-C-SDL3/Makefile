CFLAGS ?= -O2 -g
WARN = -std=c99 -Wall -Wextra -Wpedantic
INCLUDES = -Isrc -Ibuild
SDL_CFLAGS = $$(pkg-config --cflags 'sdl3 >= 3.4.0')
SDL_LIBS = $$(pkg-config --libs 'sdl3 >= 3.4.0')
COCOA ?= ../defender-OSX/defender
GAME = $(patsubst src/%.c,build/%.o,$(wildcard src/game/*.c))
HOST = $(patsubst src/%.c,build/%.o,$(wildcard src/sdl3/*.c))
COMPILE = $(CC) $(CPPFLAGS) $(INCLUDES) $(CFLAGS) $(WARN)
LINK = $(CC) $(CFLAGS) $(LDFLAGS)

.PHONY: all assets sounds clean FORCE
all: build/defender

build/defender: $(GAME) $(HOST) | assets
	$(LINK) $^ -o $@ $(SDL_LIBS) -lm

assets: build/sprites.inc sounds

# Let the converters check the selected source, even when COCOA changes.
build/sprites.inc: FORCE
	python3 tools/sprites.py "$(COCOA)" build/assets $@

sounds:
	python3 tools/sounds.py "$(COCOA)" build/assets

build/game/sprites.o: build/sprites.inc

build/game/%.o: src/game/%.c
	@mkdir -p $(@D)
	$(COMPILE) -MMD -MP -c $< -o $@

build/sdl3/%.o: src/sdl3/%.c
	@mkdir -p $(@D)
	$(COMPILE) $(SDL_CFLAGS) -MMD -MP -c $< -o $@

-include $(GAME:.o=.d) $(HOST:.o=.d)

-include tests/tests.mk

clean:
	rm -rf build
