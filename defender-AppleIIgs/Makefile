# Apple IIgs Defender. Build all three distribution disks with make release.
# Requires Golden Gate (iix and Orca/M), Cadius, Python 3 with Pillow
# and MrSprite on PATH. Override PYTHON or MRSPRITE here or on the
# command line, e.g. make dsk MRSPRITE=/path/to/MrSprite.
-include local.mk

PROGRAM := DEFENDER
TARGETOBJDIR := obj
LINKER_SCRIPT := link.scp
SRCDIR := src
TEMPLATE_DISK := appleIIgs/gsos-template.2mg
BOOT_TEMPLATE := appleIIgs/defender800.2mg
BOOT_FLOPPY := defender800.2mg
RELEASE_BOOT := dist/$(BOOT_FLOPPY)
DISK := defender.2mg
FLOPPY := defender.po
RELEASE_DISK := dist/defender.2mg
RELEASE_FLOPPY := dist/defender.po
CADIUS := cadius
MAME ?= mame
PYTHON ?= $(or $(wildcard tools/.venv/bin/python),python3)
export MRSPRITE ?= MrSprite

SOURCES := src/main.asm src/screen.asm src/game.asm src/wave.asm src/bomber.asm src/swarm.asm src/baiter.asm src/humans.asm src/combat.asm src/special.asm src/keyboard.asm src/player.asm src/laser.asm src/terrain.asm src/data.asm src/vars.asm src/sprites/SPRGAME.asm src/title.asm src/scores.asm src/sparks.asm src/frags.asm src/intro.asm src/logo.asm src/demo.asm src/script.asm src/audio.asm
OBJECTS := $(patsubst src/%.asm,obj/%.ROOT,$(SOURCES)) obj/samples.ROOT obj/kbdmode.ROOT

.PHONY: all sound art dsk floppy bootfloppy release adbtest test test-gs macros clean

all: $(PROGRAM)

$(TARGETOBJDIR) $(TARGETOBJDIR)/sprites:
	mkdir -p $@

# GNU Make 3.81 tries matching patterns in order. Handle sprites first.
obj/sprites/%.ROOT: src/sprites/%.asm src/macros.asm src/sprites/%.mac | $(TARGETOBJDIR)/sprites
	iix assemble $< keep=$(basename $@)

obj/%.ROOT: src/%.asm src/globals.asm src/macros.asm | $(TARGETOBJDIR)
	iix assemble $< keep=$(basename $@)

# The converted samples are part of the project. Only make sound needs
# ffmpeg and the sibling Cocoa tree.
sound:
	$(PYTHON) tools/mksound.py convert

obj/samples.ROOT: tools/mksound.py $(filter-out snd/siren.snd snd/doublesiren.snd,$(wildcard snd/*.snd)) | $(TARGETOBJDIR)
	$(PYTHON) tools/mksound.py obj/samples.asm
	iix assemble obj/samples.asm keep=obj/samples

# One Mr Sprite run writes the bank and all four tables. GNU Make 3.81
# has no grouped targets, so rebuild the bank if any table is missing.
SPRITE_TABLES := src/sprites/edges.asm src/sprites/jump.asm src/sprites/sine.asm src/sprites/sparks.asm
ifneq ($(filter-out $(wildcard $(SPRITE_TABLES)),$(SPRITE_TABLES)),)
.PHONY: force-sprites
src/sprites/SPRGAME.asm: force-sprites
endif
src/sprites/SPRGAME.asm: tools/mkspr.py tools/palette.txt assets/sprites.png assets/sprites.plist assets/font.png
	$(PYTHON) tools/mkspr.py

$(SPRITE_TABLES): src/sprites/SPRGAME.asm ;

obj/screen.ROOT: src/scanner.asm
# The dedicated floppy has no Finder. Select its return-to-title path
# at assembly time, leaving the desktop application's code unchanged.
obj/game.ROOT obj/game800.ROOT: src/game.asm src/globals.asm src/macros.asm src/tally.asm src/awards.asm src/sprites/edges.asm Makefile | $(TARGETOBJDIR)
	@printf '%s\n' 'BOOTDISK gequ $(if $(filter obj/game800.ROOT,$@),1,0)' ' copy src/game.asm' > $(basename $@).asm
	iix assemble $(basename $@).asm keep=$(basename $@)
obj/logo.ROOT: src/sprites/logo.asm
obj/intro.ROOT: src/sprites/intro.asm
obj/demo.ROOT: src/sprites/demo.asm
obj/script.ROOT: src/sprites/script.asm
src/sprites/logo.asm src/sprites/intro.asm: tools/mkintro.py tools/mkfx.py tools/mktitle.py tools/mkspr.py assets/signature.txt assets/logo.png assets/wessels.png assets/font.png assets/sprites.plist
	$(PYTHON) tools/mkintro.py $(basename $(notdir $@))

src/sprites/script.asm src/sprites/demo.asm: tools/mkdemo.py tools/mkintro.py tools/mkfx.py tools/mktitle.py tools/mkspr.py assets/sprites.png assets/font.png assets/sprites.plist tools/palette.txt src/data.asm src/laser.asm
	$(PYTHON) tools/mkdemo.py $(basename $(notdir $@))

obj/title.ROOT: src/sprites/title.asm src/front.asm
obj/scores.ROOT: src/scoreio.asm
obj/frags.ROOT: src/sprites/fragdata.asm src/game.mac
src/sprites/fragdata.asm: tools/mkfx.py tools/mkspr.py assets/sprites.png assets/sprites.plist tools/palette.txt
	$(PYTHON) tools/mkfx.py

obj/sparks.ROOT: src/sprites/sparks.asm
src/sprites/title.asm: tools/mktitle.py tools/mkspr.py assets/logo.png assets/wessels.png assets/font.png assets/sprites.plist
	$(PYTHON) tools/mktitle.py

obj/terrain.ROOT: src/sprites/sine.asm src/sprites/jump.asm src/sprites/ground.asm
src/sprites/ground.asm: tools/mkground.py
	$(PYTHON) tools/mkground.py

define link_game
	rm -f $@
	@echo +L > $(1)
	@printf '%s\n' $(basename $(filter %.ROOT,$^)) >> $(1)
	iix chtyp -l LINKER $(1)
	iix assemble +S $(1) keep=$@
endef

$(PROGRAM): $(OBJECTS) Makefile
	$(call link_game,$(LINKER_SCRIPT))

# The boot floppy has its own first segment. The other versions skip
# decompression and keep the original executable and memory layout.
obj/packed.asm: tools/mkpack.py src/sprites/demo.asm src/sprites/script.asm src/sprites/fragdata.asm | $(TARGETOBJDIR)
	$(PYTHON) tools/mkpack.py $@

obj/boot.ROOT: obj/packed.asm

obj/bootgame: obj/boot.ROOT $(subst obj/game.ROOT,obj/game800.ROOT,$(OBJECTS)) Makefile
	$(call link_game,obj/boot.scp)

obj/def800: obj/bootgame tools/mkpack.py
	$(PYTHON) tools/mkpack.py $< $@

art: src/sprites/SPRGAME.asm src/sprites/logo.asm src/sprites/script.asm src/sprites/intro.asm src/sprites/demo.asm src/sprites/title.asm src/sprites/fragdata.asm src/sprites/ground.asm

macros: $(SOURCES)
	iix macgen src/main.asm src/main.mac src/macros.asm /Library/GoldenGate/Libraries/ORCAInclude/m16= /Library/GoldenGate/Libraries/ORCAInclude/m16=
	iix macgen src/screen.asm src/screen.mac src/macros.asm /Library/GoldenGate/Libraries/ORCAInclude/m16= /Library/GoldenGate/Libraries/ORCAInclude/m16=
	iix macgen src/game.asm src/game.mac src/macros.asm /Library/GoldenGate/Libraries/ORCAInclude/m16= /Library/GoldenGate/Libraries/ORCAInclude/m16=
	iix macgen src/sprites/SPRGAME.asm src/sprites/SPRGAME.mac src/macros.asm /Library/GoldenGate/Libraries/ORCAInclude/m16= /Library/GoldenGate/Libraries/ORCAInclude/m16=

# Reuse up-to-date play disks so DEFENDER.HI survives.
dsk: $(DISK)
floppy: $(FLOPPY)
# Keep the play disk up to date and always produce a clean distribution copy.
bootfloppy: $(BOOT_FLOPPY) $(RELEASE_BOOT)

# Build fresh distribution images without changing played disks.
release: $(RELEASE_DISK) $(RELEASE_FLOPPY) $(RELEASE_BOOT)
.PHONY: $(RELEASE_DISK) $(RELEASE_FLOPPY) $(RELEASE_BOOT)

$(BOOT_FLOPPY) $(RELEASE_BOOT): obj/def800 $(BOOT_TEMPLATE) tools/mkdisk.py
	$(PYTHON) tools/mkdisk.py --boot-floppy "$(CADIUS)" $(BOOT_TEMPLATE) "$@"

$(DISK) $(FLOPPY) $(RELEASE_DISK) $(RELEASE_FLOPPY): $(PROGRAM) tools/mkdisk.py assets/finder.txt

$(DISK) $(RELEASE_DISK): $(TEMPLATE_DISK)
	$(PYTHON) tools/mkdisk.py "$(CADIUS)" $(TEMPLATE_DISK) "$@"

$(FLOPPY) $(RELEASE_FLOPPY):
	$(PYTHON) tools/mkdisk.py "$(CADIUS)" "$@"

# The keyboard diagnostic builds independently of the game and its artwork.
adbtest:
	$(MAKE) -f adbtest/Makefile PYTHON="$(PYTHON)" CADIUS="$(CADIUS)"

# Keep MAME's configuration and NVRAM with the other build products.
test: dsk
	mkdir -p "$(TARGETOBJDIR)/mame"
	cd "$(TARGETOBJDIR)/mame" && "$(MAME)" apple2gs -window -nomaximize -resolution 960x720 \
		-skip_gameinfo -ramsize 4M -sl7 cffa2 -hard1 "$(CURDIR)/$(DISK)"

test-gs: dsk
ifneq ($(wildcard appleIIgs/defender.gs2),)
	/Applications/GSSquared.app/Contents/MacOS/GSSquared "$(CURDIR)/appleIIgs/defender.gs2" --no-quit-confirm
else
	/Applications/GSSquared.app/Contents/MacOS/GSSquared -p 5 -ds7d1="$(CURDIR)/$(DISK)" --no-quit-confirm
endif

clean:
	rm -rf obj gif $(PROGRAM) $(DISK) $(FLOPPY) $(BOOT_FLOPPY) $(RELEASE_DISK) $(RELEASE_FLOPPY) $(RELEASE_BOOT) dist/adbtest.2mg dist/adbtest.po $(LINKER_SCRIPT) debug.map
