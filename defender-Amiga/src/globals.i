; These names reserve zero-filled memory, shared by the modules included in
; main.s. DS.L counts four-byte longs, DS.W counts two-byte words and DS.B
; counts bytes. See api.i for the fields inside each record.
        section vars,bss
rng:              ds.l 1                ; Game decisions advance this seed through uniform
visual:           ds.l 1                ; Extra sparks can use this seed without changing a wave
tick:             ds.l 1                ; Counts calls to game_tick, including pause
frame:            ds.l 1                ; Animation clock stops during pause and reassembly

; The camera sees 768 of the world's 6144 logical units. Try camera = 6000 and
; player_x = 192. Their sum is 6192, so the ship is at world X 48 after
; wrapping. All five quantities here use 16 fractional bits.
camera:           ds.l 1                ; World coordinate of the left edge
velocity:         ds.l 1                ; Travel over the terrain in one tick
player_x:         ds.l 1                ; Ship's horizontal offset within the view
player_y:         ds.l 1                ; Height above the bottom of the playfield
world_x:          ds.l 1                ; Wrapped position used by enemies and passengers
current:          ds.l 1                ; Address of the active P_SIZE record below
direction:        ds.w 1                ; +1 faces right, -1 faces left
thrusting:        ds.w 1                ; Select the loud engine and powered flame
bomb:             ds.w 1                ; One tick when a smart bomb is spent
hyper:            ds.w 1                ; Let the effects finish before flight resumes
held:             ds.w 1                ; Action bits still down at the last sample
pressed:          ds.w 1                ; New presses, including taps already released
state:            ds.w 1                ; Index into the game_tick dispatch table
players:          ds.w 1                ; One pilot or two taking turns
active:           ds.w 1                ; Zero for player one, one for player two
hud:              ds.w 1                ; Show the flight background, including in the demo
vitals:           ds.w 1                ; Add the live player's instruments
scored:           ds.w 1                ; Tell the background that points were awarded
paused:           ds.w 1                ; Keep the paused picture until another pause press
dirty:            ds.w 1                ; Scores or bindings need saving on exit
timer:            ds.w 1                ; Countdown shared by consecutive match states
flash:            ds.w 1                ; RGB value the Copper writes to colour zero

; Player records survive a change of turn. Score tables have eight rows
; apiece. Each row holds a four-byte score, three initials and a terminating
; zero.
stats:            ds.b P_SIZE*2         ; Player two starts P_SIZE bytes after player one
today:            ds.b 64               ; Reset from scoreSeed each launch
best:             ds.b 64               ; The table that travels with the saved keys
