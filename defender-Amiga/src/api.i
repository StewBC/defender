; Shared interface. Words unless specified. Coordinates in 16.16, Y up.

; Simulation distances are logical units. Project them onto the Amiga display
; only when drawing. This lets the same positions drive flight, collisions and
; the miniature scanner.
GAME_FPS             equ 30             ; Simulation ticks in a second on both PAL and NTSC
VIEW_W               equ 768            ; Width of one view before scaling to 320 pixels
VIEW_H               equ 480            ; Full height before scaling to 200 lines
FIELD_H              equ 402            ; Room below the instruments for flight
WORLD_W              equ 6144           ; Eight views laid end to end, with the ends joined

; These numbers follow the Cocoa asset list. Several comparisons rely on the
; order. For instance ais_bomb skips IDs from DB_HUMAN upwards, sparing both
; the people and the projectiles.
DB_LOGO_PNG          equ 0              ; Opening logo
DB_PLAYER            equ 1              ; The hull can use the facing (+1 or -1) as a signed ID
DB_LANDER            equ 2              ; Can pick up a human
DB_MUTANT            equ 3              ; Pursues the pilot after a successful abduction
DB_BAITER            equ 4              ; Arrives to hurry a slow wave along
DB_BOMBER            equ 5              ; Lays mines along its path
DB_POD               equ 6              ; Breaks into swarmers when destroyed
DB_SWARMER           equ 7              ; A member of the group released by a pod
DB_HUMAN             equ 8              ; First ID outside the bomb's enemy range
DB_BOMB              equ 9              ; A mine left by a bomber
DB_BULLET            equ 10             ; Enemy shot
DB_THRUST            equ 11             ; Powered exhaust frames
DB_IDLE              equ 12             ; Coasting exhaust frames
DB_LASERS            equ 13             ; Beam artwork reference
DB_COLORS            equ 14             ; Colour swatches
DB_SMARTBOMB         equ 15             ; Bomb counter artwork
DB_SPRITES_PNG       equ 16             ; Source sheet for the moving shapes
DB_FONT_PNG          equ 17             ; Source sheet for the letters
DB_WESSELS_PNG       equ 18             ; Signature sheet
DB_WESSELS           equ 19             ; Signature artwork

; Ink numbers select palette entries. In memory the four bits of a pixel live
; in four separate planes. For example yellow (0010) needs just plane 1. A
; cycle from red to white visits seven nonzero inks.
COL_BLACK            equ 0              ; Clear all four planes
COL_RED              equ 1              ; First cycling ink
COL_YELLOW           equ 2              ; Bit 1 alone
COL_GREEN            equ 3              ; Bits 0 and 1
COL_CYAN             equ 4              ; Bit 2 alone
COL_BLUE             equ 5              ; Bits 0 and 2
COL_PURPLE           equ 6              ; Bits 1 and 2
COL_WHITE            equ 7              ; All three low bits
COL_BROWN            equ 8              ; First ink to use the fourth plane

; Sound IDs index pairs of longs in sampleTable. The first points into Chip
; RAM and the second counts words of audio. paula.s decides which of the four
; channels will carry each sound.
SND_NONE             equ 0              ; Silence occupies table slot zero
SND_BOMBERDIE        equ 1
SND_HUMANCATCH       equ 2
SND_HUMANFALL        equ 3
SND_HUMANPICKUP      equ 4
SND_INBOUND          equ 5
SND_LANDERDIE        equ 6
SND_LANDERSHOOT      equ 7
SND_LASER            equ 8              ; Uses channel 2 so a shot can overlap channel 0
SND_MUTANTSHOOT      equ 9
SND_PLAYERDIE        equ 10             ; Takes over the laser channel
SND_SCORETABLE       equ 11
SND_START            equ 12
SND_SWARMERSHOOT     equ 13
SND_THRUST           equ 14             ; Channel 1 loops while the engine runs
SND_WESSELS          equ 15             ; Also heard on a successful delivery
SND_WORLDEXPLODE     equ 16             ; Channel 3 can play alongside the ship explosion
SND_COUNT            equ 17             ; Exclusive upper bound for sound_play

; K_ names a bit number for BTST or BSET. The matching INPUT_ name below is a
; mask for AND or OR. For example fire is bit 3, so INPUT_FIRE has value 8.
; Neither number is a raw keyboard code.
K_UP                 equ 0              ; Raise the ship or change an initial
K_DOWN               equ 1              ; Lower the ship or change an initial
K_THRUST             equ 2              ; Accelerate in the current direction
K_FIRE               equ 3              ; One beam per press
K_FLIP               equ 4              ; Reverse once per press
K_SMARTBOMB          equ 5              ; Spend one bomb
K_HYPER              equ 6              ; Jump to a new location
K_1PLAYER            equ 7              ; Start a solo game
K_2PLAYER            equ 8              ; Start alternating turns
K_RIGHT              equ 9              ; Horizontal navigation bits follow the flight controls
K_LEFT               equ 10
K_SELECT             equ 11             ; Accept a choice
K_CANCEL             equ 12             ; Back out of a choice
K_PREFS              equ 13             ; Preferences bit
K_PAUSE              equ 14             ; Freeze or resume play
K_CLEAR              equ 15             ; Clear a choice

INPUT_UP             equ 1<<K_UP        ; The low bit is worth one
INPUT_DOWN           equ 1<<K_DOWN      ; The next is worth two
INPUT_THRUST         equ 1<<K_THRUST    ; Combine these masks to describe simultaneous controls
INPUT_FIRE           equ 1<<K_FIRE      ; For example thrust and fire together give 4 + 8 = 12
INPUT_FLIP           equ 1<<K_FLIP
INPUT_SMARTBOMB      equ 1<<K_SMARTBOMB
INPUT_HYPER          equ 1<<K_HYPER
INPUT_1PLAYER        equ 1<<K_1PLAYER
INPUT_2PLAYER        equ 1<<K_2PLAYER
INPUT_RIGHT          equ 1<<K_RIGHT
INPUT_LEFT           equ 1<<K_LEFT
INPUT_SELECT         equ 1<<K_SELECT
INPUT_CANCEL         equ 1<<K_CANCEL
INPUT_PREFS          equ 1<<K_PREFS
INPUT_PAUSE          equ 1<<K_PAUSE
INPUT_CLEAR          equ 1<<K_CLEAR

; game_tick doubles the state number to index a table of word offsets. Keep
; this order in step with .table in match.s.
PRE_FRONTEND         equ 0              ; Set up the attract loop
FRONTEND             equ 1              ; Title, scores and demonstration
INIT_NEW_LEVEL       equ 2              ; Prepare a fresh wave population
INIT_LEVEL           equ 3              ; Return to an existing wave
PLAYING              equ 4              ; Fly, update enemies and test hits
LEVEL_CLEAR          equ 5              ; Let the last effects finish
LEVEL_STATS          equ 6              ; Award the survivor bonus
PLAYER_DIE           equ 7              ; Wait for the ship explosion
NEXT_PLAYER          equ 8              ; Decide whose turn comes next
GAME_OVER            equ 9              ; Show the final result
ENTER_INITIALS       equ 10             ; Edit a qualifying score's three letters

; Byte offsets from current. Only the score takes a long. The five enemy
; counts let a returning player pick up a partly completed wave.
P_SCORE              equ 0              ; Unsigned points earned by this player
P_LIVES              equ 4              ; Ships left
P_BOMBS              equ 6              ; Supply of smart bombs
P_WAVE               equ 8              ; Selects enemy counts and scanner frame colour
P_HUMANS             equ 10             ; People still alive on this planet
P_LANDERS            equ 12             ; Landers still to defeat
P_MUTANTS            equ 14             ; Includes converted landers
P_BOMBERS            equ 16             ; Mine layers left
P_PODS               equ 18             ; Intact pods
P_SWARMERS           equ 20             ; Released swarmers still alive
P_REMAINING          equ 22             ; Wave ends when this count reaches zero
P_GROUND             equ 24             ; Zero after the planet explodes

P_SIZE               equ 28             ; Distance to the next player's record

; A laser has both a visible shape and a collision interval. Keep the precise
; edges in 16.16 until the dashes are ready to draw. A long needs only even
; alignment on the 68000, so L_NOSE can start at byte 18.
L_X                  equ 0              ; Left edge, even for a shot travelling left
L_Y                  equ 4              ; Height of the beam
L_WIDTH              equ 8              ; Width used for hit testing
L_DIR                equ 12             ; Sign of travel at launch

L_POSE               equ 14             ; Step in the beam animation
L_COL                equ 16             ; Colour cycle index before conversion to an ink
L_NOSE               equ 18             ; Screen X of the muzzle at launch

L_HIT                equ 22             ; Cleared when the slot is reused
L_SIZE               equ 24             ; Bytes to skip to reach the next beam

; Two guard words either side permit spill and clipping in a single blit.
PLANE                equ 48             ; 4 hidden bytes + 40 visible + 4 hidden
STRIDE               equ PLANE*4        ; Advance one line in the same plane (192 bytes)
