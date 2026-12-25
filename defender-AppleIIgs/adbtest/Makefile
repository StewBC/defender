# Run from defender-AppleIIgs/ with make adbtest.
OUT := obj/adb
PYTHON ?= python3
CADIUS ?= cadius

.PHONY: all
all: $(OUT)/ADBTEST
	$(PYTHON) adbtest/disk.py "$(CADIUS)"

$(OUT)/ADBTEST: adbtest/adbtest.asm adbtest/Makefile src/macros.asm src/globals.asm src/keyboard.asm src/kbdmode.asm
	mkdir -p $(OUT)
	iix assemble $< keep=$(OUT)/probe
	iix assemble src/keyboard.asm keep=$(OUT)/keyboard
	iix assemble src/kbdmode.asm keep=$(OUT)/kbdmode
	iix link $(OUT)/probe $(OUT)/keyboard $(OUT)/kbdmode keep=$@
