;-----------------------------------------------------------------------------
; globals.asm
; Defender for the Apple IIgs
;-----------------------------------------------------------------------------

; GEQU gives a name to a value at assembly time. For example, SCREEN_BASE
; names a 24-bit address. The first two hex digits select the bank and the
; last four select a byte in it.
SCREEN_BASE               gequ  $012000                                        ; First pair of pixels in bank $01
SCREEN_ROW_BASE           gequ  $010000                                        ; Add only the bank, dt_rows includes $2000
SCANLINE_CONTROL_BYTE     gequ  $019D00                                        ; One control byte per row selects mode and palette
PALETTE_BASE              gequ  $019E00                                        ; Sixteen palettes of 16 two-byte colours
SHR                       gequ  $01C029                                        ; Video mode switch used on entry and exit
BORDER                    gequ  $01C034                                        ; Colour surrounding the picture
SHADOWR                   gequ  $01C035                                        ; Clear inhibit bits to mirror writes to video RAM
RASTER_LINE               gequ  $E0C02E                                        ; Upper bits of the line the beam is scanning
TOOLBOXROM                gequ  $E10000                                        ; Long call here with a tool selector in X
GSOS                      gequ  $E100A8                                        ; GS/OS reads the call number after the JSL

SCREENW                   gequ  320                                            ; Super Hi-Res pixels across in 16-colour mode
SCREENH                   gequ  200                                            ; Visible scan lines from 0 through 199
SCREEN_BYTES              gequ  160*200                                        ; Two pixels per byte in this mode
HUD_H                     gequ  32                                             ; Scores and scanner occupy the first 32 rows
PLAY_TOP                  gequ  32                                             ; First row available to the ship
NTSC_TOP                  gequ  $100                                           ; Hardware count at the first visible row
NTSC_LINES                gequ  262                                            ; Include the time the beam spends offscreen

; A four-bit pixel selects one of sixteen colours. See dt_palette for the
; red, green and blue values. On HUD rows we can change the last few colours
; independently of the playfield.
COLOR_BLACK               gequ  0                                              ; Two black pixels make a zero byte
COLOR_WHITE               gequ  1                                              ; The scanner brackets use $1111 for four whites
COLOR_RED                 gequ  2                                              ; First colour in the repeating frame table
COLOR_CYAN                gequ  3
COLOR_MAGENTA             gequ  4
COLOR_GREEN               gequ  5
COLOR_BLUE                gequ  6
COLOR_YELLOW              gequ  7                                              ; Wave one's frame and the ship's yellow sparks
COLOR_ORANGE              gequ  8                                              ; Final colour of the ship explosion
COLOR_GRAY                gequ  9
COLOR_BROWN               gequ  10                                             ; The scanner ridge uses $A in either nibble
COLOR_LANDER              gequ  11

; The camera sees one eighth of the world at a time. Positions wrap from
; 2559 to 0. The star pattern repeats every 320 pixels, but the mountains
; run all the way around.
WORLD_W                   gequ  2560                                           ; Eight screen widths
WALK_STRIDE               gequ  20                                             ; Choose another walking goal after 20 steps
STRIP_W                   gequ  8                                              ; Distance between adjacent terrain samples
NUM_STRIPS                gequ  WORLD_W/STRIP_W                                ; 320 heights for terrainInit to interpolate
STARS_PER_SCREEN          gequ  25                                             ; Each star has a row to itself
STAR_TOP                  gequ  34                                             ; First possible star row
STAR_BOTTOM               gequ  124                                            ; First row below the sky, leaving 124 clear

; Slot offsets count bytes. World X and Y belong to the object.
; Each slot has a word in each of several arrays. X = 4 selects the third
; actor's X position, Y position and state without changing X between loads.
; An end offset always points just past the last slot.
GROUP_SIZE                gequ  5                                              ; Landers per scheduled arrival
LANDERS                   gequ  GROUP_SIZE*3                                   ; Fifteen slots shared with mutants
GROUP_DELAY               gequ  8*60                                           ; Eight seconds between full groups at 60 Hz
BURST_TICKS               gequ  20                                             ; Ten outward poses, two updates apiece
HUMAN_BURST               gequ  18                                             ; Shorter burst when a laser hits a person
HUMAN_START               gequ  LANDERS*2                                      ; First human follows 15 two-byte lander entries
SPR_END                   gequ  HUMAN_START+20                                 ; Ten humans occupy the next twenty bytes
BOMBER_START              gequ  SPR_END                                        ; Bomber slots follow the last human
BOMBER_MAX                gequ  7                                              ; Full formation from wave six on
POD_START                 gequ  BOMBER_START+BOMBER_MAX*2                      ; First pod after room for all seven bombers
POD_MAX                   gequ  5                                              ; One to five pods from wave two onwards
SWARM_START               gequ  POD_START+POD_MAX*2                            ; Reserve all five pod slots before the children
BAITER_START              gequ  SWARM_START+POD_MAX*16                         ; Allow eight two-byte entries per pod
BAITER_MAX                gequ  8                                              ; Reuse these slots after the bursts finish
BAITER_BASE               gequ  66*4                                           ; First baiter pose, four bytes per aligned pair
BAITER_DELAY              gequ  8*60                                           ; Eight seconds of flight before a baiter is due
INTERCEPT                 gequ  13                                             ; State of a baiter chasing past the ship
ACTOR_END                 gequ  BAITER_START+BAITER_MAX*2                      ; End of all 85 actor slots in bytes
POD_BASE                  gequ  62*4                                           ; Offset of the first of three pod pictures
SWARM_BASE                gequ  65*4                                           ; Single swarmer picture after the pods
DRIFTING                  gequ  9                                              ; A pod moving through the world
NEWBORN                   gequ  10                                             ; A swarmer just released at its parent's centre
SCATTER                   gequ  11                                             ; Initial outward flight after a pod opens
PURSUIT                   gequ  12                                             ; Turn towards and then past the ship
BOMBER_BASE               gequ  14*4                                           ; First bomber after nine landers and five mutants
FLYING                    gequ  8                                              ; A bomber has finished assembling
BOMB_END                  gequ  16*2                                           ; Room for sixteen world-space bombs
BOMB_LIFE                 gequ  120                                            ; Two seconds of visible bomb life

; landState also serves the other enemy types. Zero is an empty slot.
; Arriving and exploding actors still draw, but neither can ram the ship.
ARRIVING                  gequ  1                                              ; Pieces coming together before flight
APPROACH                  gequ  2                                              ; Lander moving towards its first patrol height
PATROL                    gequ  3                                              ; Look for a walker while drifting
DESCEND                   gequ  4                                              ; Line up with a reserved human and drop towards it
EXPLODING                 gequ  5                                              ; Leave this slot alive for the burst timer
HOIST                     gequ  6                                              ; Lift the captive towards the ceiling
HUNT                      gequ  7                                              ; A mutant taking the short way round to the ship
MUTANT_BASE               gequ  9*4                                            ; Skip nine pairs of even and odd lander drawings
DEBRIS_END                gequ  32*2                                           ; 32 pieces of ground, one word per list entry
DEBRIS_TICKS              gequ  270                                            ; Four and a half seconds including the flash
FLASH_END                 gequ  DEBRIS_TICKS-6                                 ; Six white updates before the pieces separate

; Humans have their own states in humanState. Separating selection from lift
; matters when the lander gets shot on the way down. The person can resume
; walking without a fall.
WALKING                   gequ  0                                              ; Free to walk and available to a lander
SELECTED                  gequ  1                                              ; Reserved for one lander but still on the ground
LIFTED                    gequ  2                                              ; Being carried up by a lander
FALLING                   gequ  3                                              ; Released in mid-air, the ship can catch them
CARRIED                   gequ  4                                              ; Travelling on the player's hull
LOST                      gequ  5                                              ; Gone for the rest of this player's game
HUMAN_H                   gequ  8                                              ; Head to feet in screen pixels
HUMAN_W                   gequ  3                                              ; Width used for drawing and laser hits
FATAL_TICKS               gequ  100                                            ; Landing on update 100 is already too late
BOLT_END                  gequ  8*2                                            ; Eight enemy shots shared among the shooters
; Flight bands, wave captions, turn or GAME OVER, rescue scores.
; Each range needs one word per table. Allow three for stars, ground and
; ship, four for the tally, one for messages and one for rescue awards. The
; masks below let those rows share a group with moving actors.
RANGE_END                 gequ  ACTOR_END+BOLT_END+BOMB_END+6+8+2+2            ; Room for 118 intervals at two bytes each
TALLY_TITLE               gequ  $08                                            ; ATTACK WAVE and the wave number
TALLY_COMPLETE            gequ  $10                                            ; COMPLETED line
TALLY_BONUS               gequ  $20                                            ; BONUS X 100 line
TALLY_PEOPLE              gequ  $40                                            ; Row of people counted so far
TALLY_ROWS                gequ  $78                                            ; Test all four tally bits together
MESSAGE_ROWS              gequ  $80                                            ; Player announcement or GAME OVER
BONUS_POINTS              gequ  10000                                          ; Points between awards of a ship and a bomb
DEATH_TICKS               gequ  90                                             ; Hold the burst for a second and a half
SPARK_END                 gequ  24*4*2                                         ; 24 directions and four speeds, one word apiece
IN_START                  gequ  $40                                            ; Key 1 starts a solo match
IN_TWO                    gequ  $400                                           ; Key 2 starts alternating turns
IN_BOTH                   gequ  IN_START+IN_TWO                                ; Look for either start key in one test
IN_SMART                  gequ  $100                                           ; P spends a bomb
IN_HYPER                  gequ  $200                                           ; Q requests a jump
HYPER_TICKS               gequ  32                                             ; Updates for the ship to come back together
HULL_PIXELS               gequ  44                                             ; Only the lit hull pixels need jump records
; Widest leftward spread is the baiter at -55 plus 17 of drift.
FX_RADIUS                 gequ  72                                             ; Allow for pieces reaching in from offscreen
SHOT_END                  gequ  6*2                                            ; Up to six player lasers in flight
GROUND_TOP                gequ  125                                            ; Highest row touched by the ridge
GROUND_BOTTOM             gequ  184                                            ; Exclusive lower bound of the terrain band
SHIP_W                    gequ  15                                             ; Collision box excludes the engine flame
SHIP_H                    gequ  6                                              ; A top row of 194 leaves room for the full hull
SHIP_RIGHT_X              gequ  80                                             ; Settle on the left when firing right
SHIP_LEFT_X               gequ  240                                            ; Slide across to look left after a reversal
SHIP_Y                    gequ  102                                            ; Starting top row on each life

; Direct page. $00-$0E are scratch, also used at startup by terrainInit.
; The 65816 adds these one-byte offsets to its direct page register. Each
; name here refers to a word. For example, zCamX uses bytes $16 and $17. The
; first eight words change jobs from routine to routine.
zTemp00                   gequ  $00                                            ; First scratch word, holds height at startup
zTemp01                   gequ  $02                                            ; Terrain slope during startup
zTemp02                   gequ  $04                                            ; Step direction while expanding a strip
zTemp03                   gequ  $06                                            ; Fraction left over while drawing a slope
zTemp04                   gequ  $08                                            ; Pixels still to fill in this strip
zTemp05                   gequ  $0A                                            ; Holds the bottom row bound in prepareFX
zTemp06                   gequ  $0C                                            ; Old top row while preparing an actor effect
zTemp07                   gequ  $0E                                            ; Old bottom bound during the same calculation
zBandEnd                  gequ  $10                                            ; Row the beam must reach before we can draw
zWraps                    gequ  $12                                            ; Refresh boundaries crossed during this update
zScanPrev                 gequ  $14                                            ; Previous raster sample, used to detect a wrap
zCamX                     gequ  $16                                            ; World pixel at the left of the view
zFrame                    gequ  $18                                            ; Flight updates, stopped during pause
zMisses                   gequ  $1A                                            ; Updates that ran into another refresh
zActiveShots              gequ  $1C                                            ; Live player lasers, not the enemy bolts
zShotCycle                gequ  $1E                                            ; Cycles through 28 shots for the laser colours
zPaused                   gequ  $20                                            ; Hold play while still polling the keyboard
zOldCam                   gequ  $22                                            ; Last camera X, needed to erase the old terrain
zShipWorld                gequ  $24                                            ; Left edge of the hull in the wrapping world
zWorldFrac                gequ  $26                                            ; Remainder after moving whole world pixels
zVelocity                 gequ  $28                                            ; Signed world speed in 1024ths of a pixel
zAccel                    gequ  $2A                                            ; Slope used to ease towards thrust or rest
zFacing                   gequ  $2C                                            ; Zero looks right, nonzero looks left
zBlips                    gequ  $2E                                            ; Byte length of the scanner's restore list
zSlide                    gequ  $30                                            ; Horizontal hull position in 64ths of a pixel
zSlideSpeed               gequ  $32                                            ; Slope for the slide across the screen
zGroundEnd                gequ  $34                                            ; End offset for a compiled ridge pass
zWalkSeed                 gequ  $36                                            ; Private sequence for directions and walking goals
zGlyphInk                 gequ  $38                                            ; Colour mask for lettering and awards
zFinishLine               gequ  $3A                                            ; Last completion time in lines from the HUD edge
zMaxFinish                gequ  $3C                                            ; Latest finish seen over the measured updates
zSkyFinish                gequ  $3E                                            ; Raster sample after restoring the stars
zGroundFinish             gequ  $40                                            ; Raster sample after the terrain pass
zHudFinish                gequ  $42                                            ; Raster sample after updating the top panel

; The keyboard handler combines these bits in a word. Holding thrust and
; fire sets $04 + $08 = $0C. Reading zPressed instead of zHeld lets a single
; press fire just one laser.
IN_UP                     gequ  $01                                            ; A climbs or advances a letter
IN_DOWN                   gequ  $02                                            ; Z dives or backs up a letter
IN_THRUST                 gequ  $04                                            ; O accelerates in the facing direction
IN_FIRE                   gequ  $08                                            ; Space fires or accepts an initial
IN_FLIP                   gequ  $10                                            ; I reverses once per press
IN_PAUSE                  gequ  $20                                            ; Esc pauses, then quits if pressed again
zHeld                     gequ  $44                                            ; Bits for keys that are down
zPressed                  gequ  $46                                            ; New presses since the previous poll
zShipX                    gequ  $4C                                            ; Rounded screen X, distinct from zShipWorld
zShipY                    gequ  $4E                                            ; Top row of the hull
zShipAddress              gequ  $50                                            ; Old hull and exhaust address, zero if absent
zHyper                    gequ  $52                                            ; Jump step, zero in ordinary flight
zAnim                     gequ  $54                                            ; Ship animation counter wraps every 24 updates
zStarCam                  gequ  $56                                            ; Camera X reduced to one screen width
zThrust                   gequ  $58                                            ; Thrust input for this update including quick taps

; The laser planner works on one shot at a time. It collects the pixels to
; draw and extends the ship's range so the beam passes all the affected rows
; before we erase anything.
zShotSlot                 gequ  $5A                                            ; Offset of the laser being planned
zShotRow                  gequ  $5C                                            ; Start of the beam row in bank $01
zShotInk                  gequ  $5E                                            ; Beam colour word or white tip
zShotOrigin               gequ  $60                                            ; Screen X from which the runs are measured
zShotStep                 gequ  $62                                            ; Offset of the current two-update pose
zShotRun                  gequ  $64                                            ; Start of this pose in beamRuns
zShotDX                   gequ  $66                                            ; Sign tells the hit test which end leads
zBeamEnd                  gequ  $68                                            ; Bytes used in each list of planned laser words
zFloor                    gequ  $6A                                            ; First row below the hull, beams and ship effects
zOldFloor                 gequ  $6C                                            ; Keep the previous bottom for the last erase
zCeiling                  gequ  $6E                                            ; Highest row in the new ship group
zOldCeiling               gequ  $70                                            ; Highest row touched last time
zScore                    gequ  $72                                            ; Low score word, scoreHigh holds the rest
zLastScore                gequ  $74                                            ; Low word already shown on the panel
zAlive                    gequ  $76                                            ; Live and arriving landers including mutants
zArrival                  gequ  $78                                            ; Updates until the next scheduled group
zRandom                   gequ  $7A                                            ; Lander movement and placement seed
zLanderFrame              gequ  $7C                                            ; Offset of the current lander drawing

; Sort by top row and extend the group's bottom as more ranges join it. The
; masks describe everything to erase and repaint in one pass behind the
; beam.
zRanges                   gequ  $7E                                            ; Byte length of the list to sort
zRangeIndex               gequ  $80                                            ; Resume the scan here after painting a group
zGroup                    gequ  $82                                            ; Background, hull, captions and enemy shot bits
zBottom                   gequ  $84                                            ; First line clear of the whole overlap chain
zFXEnd                    gequ  $86                                            ; Stop offset for the current fragment pass
zFXIndex                  gequ  $88                                            ; Start of the actor's visible fragment list
zPeople                   gequ  $8A                                            ; People in this group plus bit 15 for rescue scores
zHumans                   gequ  $8C                                            ; People still alive anywhere in the world
zWalkClock                gequ  $8E                                            ; Take a walking step every 20 updates
zLives                    gequ  $90                                            ; Stock after charging any ship already hit
zDeath                    gequ  $92                                            ; Updates left in the ship explosion
zHit                      gequ  $94                                            ; Count impacts, charge at most one life
zGameOver                 gequ  $96                                            ; Hold for GAME OVER and possible initials
zPending                  gequ  $98                                            ; Landers and mutants waiting to enter
zFireSeed                 gequ  $9A                                            ; Separate rolls for enemy firing intervals
zBolts                    gequ  $9C                                            ; Active enemy projectiles
zSparkEnd                 gequ  $9E                                            ; Byte length of the spark list awaiting erasure
zSparkNext                gequ  $A0                                            ; Write offset during planning, then length to draw
zSparkInk                 gequ  $A2                                            ; A colour repeated for both pixels in the byte
zLastLives                gequ  $A4                                            ; Ship count already displayed
zLastOver                 gequ  $A6                                            ; Saved GAME OVER layout to erase
zLanders                  gequ  $A8                                            ; Lander and mutant bits for the current group
zSpawnEnd                 gequ  $AA                                            ; Next unused lander slot for this life
zWave                     gequ  $AC                                            ; Current player's wave, starting at one
zTally                    gequ  $AE                                            ; Time until the next survivor or the new wave
zRevealed                 gequ  $B0                                            ; Number of survivors paid for so far
zLastReveal               gequ  $B2                                            ; How many of those icons were painted
zMutants                  gequ  $B4                                            ; All surviving mutants including queued ones
zQueuedMutants            gequ  $B6                                            ; The mutant part of zPending
zGone                     gequ  $B8                                            ; Planet lost for this player
zDebris                   gequ  $BA                                            ; Remaining flash and breakup time
zDebrisEnd                gequ  $BC                                            ; Byte length of the old debris list
zDebrisNext               gequ  $BE                                            ; Byte length of the pieces ready to draw
zDebrisCam                gequ  $C0                                            ; Camera within the repeating sky at planet loss

zBombers                  gequ  $C2                                            ; Survivors including those still to arrive
zBomberDue                gequ  $C4                                            ; Delay before the formation assembles
zBomberEnd                gequ  $C6                                            ; First slot beyond the allocated formation
zBomberMask               gequ  $C8                                            ; Bombers to erase and paint in this group
zBombMask                 gequ  $CA                                            ; One bit per bomb in the overlap group
zBomberSeed               gequ  $CC                                            ; Private formation and bomb drop rolls
zFrequency                gequ  $CE                                            ; Waves in the bomber path per trip round the world
zSineBase                 gequ  $D0                                            ; Offset of the chosen amplitude in the sine table
zPose                     gequ  $D2                                            ; Word offset for one of sixteen rolling poses
zShade                    gequ  $D4                                            ; Select one of three sets of bomber colours
zBomberArt                gequ  $D6                                            ; Drawing offset combining roll and colour
zBomberTick               gequ  $D8                                            ; Shared clock for assembly, rolling and drops
zBombCount                gequ  $DA                                            ; Number of occupied bomb slots
zBombPainted              gequ  $DC                                            ; Previous count keeps the last erase alive
zRangeBomber              gequ  $DE                                            ; Bomber bit to attach to the next range
zRangeBomb                gequ  $E0                                            ; Bomb bit to attach to the next range

zPods                     gequ  $E2                                            ; Pods still counted towards the wave
zSwarmers                 gequ  $E4                                            ; Released or returning swarmers still to kill
zPodDue                   gequ  $E6                                            ; Delay before pods and returning swarmers enter
zSwarmEnd                 gequ  $E8                                            ; First free swarmer slot
zSwarmPainted             gequ  $EA                                            ; Previous limit for erasing departed swarmers
zPodSeed                  gequ  $EC                                            ; Random sequence for pods and swarmers
zPodArt                   gequ  $EE                                            ; Offset of the current pod drawing
zPodClock                 gequ  $F0                                            ; Delay to the next pod picture
zGroupCount               gequ  $F2                                            ; Byte length of groupSwarm for this overlap chain

zBaitDue                  gequ  $F4                                            ; Time left before another baiter can enter
zBaitEnd                  gequ  $F6                                            ; End of the baiter slots we need to visit
zBaitPainted              gequ  $F8                                            ; Previous limit keeps old pixels in the scan
zBaitReset                gequ  $FA                                            ; A wave enemy kill requests a fresh delay
zBaitSeed                 gequ  $FC                                            ; Baiter movement and firing sequence
zSmart                    gequ  $FE                                            ; Smart bombs remaining for the active player

; Byte offsets into clipPtr in tools/mksound.py.
; Each sample address takes four bytes. The first clip is at offset zero,
; the next at four and so on. These values also fit in the low byte of a
; queued sound request.
SFX_BOMBERDIE             gequ  0                                              ; First entry, a bomber destroyed
SFX_CATCH                 gequ  4                                              ; Catch a falling human on the hull
SFX_FALL                  gequ  8                                              ; A laser frees a captive
SFX_PICKUP                gequ  12                                             ; Lander starts hoisting a human
SFX_INBOUND               gequ  16                                             ; One alert for a visible arriving group
SFX_LANDERDIE             gequ  20                                             ; Also used for a successful smart bomb
SFX_LANDERSHOOT           gequ  24                                             ; Baiters share the ordinary lander shot
SFX_LASER                 gequ  28                                             ; Player fire has a separate oscillator pair per side
SFX_MUTANTSHOOT           gequ  32                                             ; The hunter's shot has its own sound
SFX_PLAYERDIE             gequ  36                                             ; Ship explosion can overlap the planet loss
SFX_SCORETABLE            gequ  40                                             ; Prompt for a new high score name
SFX_START                 gequ  44                                             ; Once at the start of a match
SFX_SWARMERSHOOT          gequ  48                                             ; Swarmer fire uses the shared bolt pool
SFX_WESSELS               gequ  52                                             ; Signature, safe landing and delivery
SFX_WORLD                 gequ  56                                             ; Planet breaks up after the final loss
SFX_THRUST                gequ  60                                             ; Resident loop, quieter when coasting

; Order of the Cocoa sound calls within a play tick. IIgs movement,
; firing and contact passes visit these events in a different order.
; Add one of these high bytes to a sample offset. queueCue keeps the later
; event in this order, and the latest call wins a tie. playCue strips the
; high byte before looking up the sound.
CUE_RETURN                gequ  $100                                           ; Set a passenger down on the ground
CUE_ENTRY                 gequ  $200                                           ; Group arriving in view
CUE_HUMAN                 gequ  $300                                           ; A falling person reaches the ground
CUE_ENEMY                 gequ  $400                                           ; Enemy fire or pickup
CUE_CATCH                 gequ  $500                                           ; Player catches someone in mid-air
CUE_HIT                   gequ  $600                                           ; Laser impact gets the last word
