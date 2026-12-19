# NeXTSTEP 3.3. Workspace launches the matching executable inside the wrapper.
APP = Defender.app
ICON = -sectcreate __ICON __header icon.hdr -sectcreate __ICON app ship.tif \
       -segprot __ICON r r
CC = cc
CFLAGS = -O -I/NextDeveloper/Headers
LIBS = -lNeXT_s -lsys_s
OBJS = entry.o text.o hud.o scores.o front.o intro.o demo.o \
       defender.o audio.o blit.o world.o scanner.o player.o wave.o match.o

all: $(APP)/Defender $(APP)/sounds

$(APP)/Defender: $(OBJS) icon.hdr ship.tif makefile
	test -d $(APP) || mkdir $(APP)
	$(CC) $(CFLAGS) -o $@ $(OBJS) $(ICON) $(LIBS)

$(APP)/sounds: sounds/*.snd
	test -d $(APP) || mkdir $(APP)
	test -d $@ || mkdir $@
	cp $? $@/

audio.o: audio.m audio.h resource.h
	$(CC) $(CFLAGS) -c audio.m

blit.o: blit.c blit.h scanner.h
	$(CC) $(CFLAGS) -c blit.c

defender.o: defender.m audio.h blit.h demo.h entry.h front.h hud.h intro.h logo.h match.h player.h scanner.h scores.h text.h wave.h sprites.h world.h
	$(CC) $(CFLAGS) -c defender.m

demo.o: demo.c blit.h demo.h entry.h intro.h match.h player.h scanner.h text.h wave.h world.h
	$(CC) $(CFLAGS) -c demo.c

entry.o: entry.c blit.h entry.h intro.h match.h player.h scanner.h wave.h sprites.h
	$(CC) $(CFLAGS) -c entry.c

front.o: front.c blit.h front.h match.h scores.h text.h
	$(CC) $(CFLAGS) -c front.c

hud.o: hud.c blit.h hud.h match.h scores.h text.h
	$(CC) $(CFLAGS) -c hud.c

intro.o: intro.c blit.h intro.h logo.h text.h wessels.h
	$(CC) $(CFLAGS) -c intro.c

match.o: match.c audio.h blit.h demo.h intro.h match.h player.h scores.h wave.h world.h
	$(CC) $(CFLAGS) -c match.c

player.o: player.c audio.h blit.h entry.h match.h player.h scanner.h scores.h wave.h world.h
	$(CC) $(CFLAGS) -c player.c

scanner.o: scanner.c blit.h scanner.h world.h
	$(CC) $(CFLAGS) -c scanner.c

scores.o: scores.c blit.h resource.h scores.h
	$(CC) $(CFLAGS) -c scores.c

text.o: text.c blit.h font.h text.h
	$(CC) $(CFLAGS) -c text.c

wave.o: wave.m audio.h blit.h entry.h match.h player.h scanner.h text.h wave.h world.h
	$(CC) $(CFLAGS) -c wave.m

world.o: world.c blit.h scanner.h world.h
	$(CC) $(CFLAGS) -c world.c

clean:
	rm -f $(OBJS) $(APP)/Defender $(APP)/sounds/*.snd
	@rmdir $(APP)/sounds $(APP) 2>/dev/null || true
