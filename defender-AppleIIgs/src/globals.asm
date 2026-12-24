;-----------------------------------------------------------------------------
; globals.asm
; Defender for the Apple IIgs
;-----------------------------------------------------------------------------

SCREEN_BASE               gequ  $012000
SCREEN_ROW_BASE           gequ  $010000   ; dt_rows already includes $2000
SCANLINE_CONTROL_BYTE     gequ  $019D00
PALETTE_BASE              gequ  $019E00
SHR                       gequ  $01C029
BORDER                    gequ  $01C034
SHADOWR                   gequ  $01C035
RASTER_LINE               gequ  $E0C02E
TOOLBOXROM                gequ  $E10000
GSOS                      gequ  $E100A8

SCREENW                   gequ  320
SCREENH                   gequ  200
SCREEN_BYTES              gequ  160*200
HUD_H                     gequ  32
PLAY_TOP                  gequ  32
NTSC_TOP                  gequ  $100
NTSC_LINES                gequ  262

COLOR_BLACK               gequ  0
COLOR_WHITE               gequ  1
COLOR_RED                 gequ  2
COLOR_CYAN                gequ  3
COLOR_MAGENTA             gequ  4
COLOR_GREEN               gequ  5
COLOR_BLUE                gequ  6
COLOR_YELLOW              gequ  7
COLOR_ORANGE              gequ  8
COLOR_GRAY                gequ  9
COLOR_BROWN               gequ  10
COLOR_LANDER              gequ  11

WORLD_W                   gequ  2560
WALK_STRIDE               gequ  20
STRIP_W                   gequ  8
NUM_STRIPS                gequ  WORLD_W/STRIP_W
STARS_PER_SCREEN          gequ  25
STAR_TOP                  gequ  34
STAR_BOTTOM               gequ  124

; Slot offsets count bytes. World X and Y belong to the object.
GROUP_SIZE                gequ  5
LANDERS                   gequ  GROUP_SIZE*3
GROUP_DELAY               gequ  8*60
BURST_TICKS               gequ  20
HUMAN_BURST               gequ  18
HUMAN_START               gequ  LANDERS*2
SPR_END                   gequ  HUMAN_START+20
BOMBER_START              gequ  SPR_END
BOMBER_MAX                gequ  7
POD_START                 gequ  BOMBER_START+BOMBER_MAX*2
POD_MAX                   gequ  5
SWARM_START               gequ  POD_START+POD_MAX*2
BAITER_START              gequ  SWARM_START+POD_MAX*16
BAITER_MAX                gequ  8
BAITER_BASE               gequ  66*4
BAITER_DELAY              gequ  8*60
INTERCEPT                 gequ  13
ACTOR_END                 gequ  BAITER_START+BAITER_MAX*2
POD_BASE                  gequ  62*4
SWARM_BASE                gequ  65*4
DRIFTING                  gequ  9
NEWBORN                   gequ  10
SCATTER                   gequ  11
PURSUIT                   gequ  12
BOMBER_BASE               gequ  14*4
FLYING                    gequ  8
BOMB_END                  gequ  16*2
BOMB_LIFE                 gequ  120
ARRIVING                  gequ  1
APPROACH                  gequ  2
PATROL                    gequ  3
DESCEND                   gequ  4
EXPLODING                 gequ  5
HOIST                     gequ  6
HUNT                      gequ  7
MUTANT_BASE               gequ  9*4       ; after nine lander A/B pairs
DEBRIS_END                gequ  32*2
DEBRIS_TICKS              gequ  270
FLASH_END                 gequ  DEBRIS_TICKS-6
WALKING                   gequ  0
SELECTED                  gequ  1
LIFTED                    gequ  2
FALLING                   gequ  3
CARRIED                   gequ  4
LOST                      gequ  5
HUMAN_H                   gequ  8
HUMAN_W                   gequ  3
FATAL_TICKS               gequ  100
BOLT_END                  gequ  8*2
; Flight bands, wave captions, turn or GAME OVER, rescue scores.
RANGE_END                 gequ  ACTOR_END+BOLT_END+BOMB_END+6+8+2+2
TALLY_TITLE               gequ  $08
TALLY_COMPLETE            gequ  $10
TALLY_BONUS               gequ  $20
TALLY_PEOPLE              gequ  $40
TALLY_ROWS                gequ  $78
MESSAGE_ROWS              gequ  $80
BONUS_POINTS              gequ  10000
DEATH_TICKS               gequ  90
SPARK_END                 gequ  24*4*2
IN_START                  gequ  $40
IN_TWO                    gequ  $400
IN_BOTH                   gequ  IN_START+IN_TWO
IN_SMART                  gequ  $100
IN_HYPER                  gequ  $200
HYPER_TICKS               gequ  32
HULL_PIXELS               gequ  44
; Widest leftward spread is the baiter at -55 plus 17 of drift.
FX_RADIUS                 gequ  72
SHOT_END                  gequ  6*2
GROUND_TOP                gequ  125
GROUND_BOTTOM             gequ  184
SHIP_W                    gequ  15
SHIP_H                    gequ  6
SHIP_RIGHT_X              gequ  80
SHIP_LEFT_X               gequ  240
SHIP_Y                    gequ  102

; Direct page. $00-$0E are scratch, also used at startup by terrainInit.
zTemp00                   gequ  $00
zTemp01                   gequ  $02
zTemp02                   gequ  $04
zTemp03                   gequ  $06
zTemp04                   gequ  $08
zTemp05                   gequ  $0A
zTemp06                   gequ  $0C
zTemp07                   gequ  $0E
zBandEnd                  gequ  $10
zWraps                    gequ  $12
zScanPrev                 gequ  $14
zCamX                     gequ  $16
zFrame                    gequ  $18
zMisses                   gequ  $1A
zActiveShots              gequ  $1C
zShotCycle                gequ  $1E
zPaused                   gequ  $20
zOldCam                   gequ  $22
zShipWorld                gequ  $24
zWorldFrac                gequ  $26
zVelocity                 gequ  $28
zAccel                    gequ  $2A
zFacing                   gequ  $2C
zBlips                    gequ  $2E
zSlide                    gequ  $30
zSlideSpeed               gequ  $32
zGroundEnd                gequ  $34
zWalkSeed                 gequ  $36
zGlyphInk                 gequ  $38
zFinishLine               gequ  $3A
zMaxFinish                gequ  $3C
zSkyFinish                gequ  $3E
zGroundFinish             gequ  $40
zHudFinish                gequ  $42

IN_UP                     gequ  $01
IN_DOWN                   gequ  $02
IN_THRUST                 gequ  $04
IN_FIRE                   gequ  $08
IN_FLIP                   gequ  $10
IN_PAUSE                  gequ  $20
zHeld                     gequ  $44
zPressed                  gequ  $46
zShipX                    gequ  $4C
zShipY                    gequ  $4E
zShipAddress              gequ  $50
zHyper                    gequ  $52
zAnim                     gequ  $54
zStarCam                  gequ  $56
zThrust                   gequ  $58
zShotSlot                 gequ  $5A
zShotRow                  gequ  $5C
zShotInk                  gequ  $5E
zShotOrigin               gequ  $60
zShotStep                 gequ  $62
zShotRun                  gequ  $64
zShotDX                   gequ  $66
zBeamEnd                  gequ  $68
zFloor                    gequ  $6A
zOldFloor                 gequ  $6C
zCeiling                  gequ  $6E
zOldCeiling               gequ  $70
zScore                    gequ  $72
zLastScore                gequ  $74
zAlive                    gequ  $76
zArrival                  gequ  $78
zRandom                   gequ  $7A
zLanderFrame              gequ  $7C
zRanges                   gequ  $7E
zRangeIndex               gequ  $80
zGroup                    gequ  $82
zBottom                   gequ  $84
zFXEnd                    gequ  $86
zFXIndex                  gequ  $88
zPeople                   gequ  $8A
zHumans                   gequ  $8C
zWalkClock                gequ  $8E
zLives                    gequ  $90
zDeath                    gequ  $92
zHit                      gequ  $94
zGameOver                 gequ  $96
zPending                  gequ  $98
zFireSeed                 gequ  $9A
zBolts                    gequ  $9C
zSparkEnd                 gequ  $9E
zSparkNext                gequ  $A0
zSparkInk                 gequ  $A2
zLastLives                gequ  $A4
zLastOver                 gequ  $A6
zLanders                  gequ  $A8
zSpawnEnd                 gequ  $AA
zWave                     gequ  $AC
zTally                    gequ  $AE
zRevealed                 gequ  $B0
zLastReveal               gequ  $B2
zMutants                  gequ  $B4       ; surviving, including queued
zQueuedMutants            gequ  $B6       ; subset of zPending
zGone                     gequ  $B8
zDebris                   gequ  $BA
zDebrisEnd                gequ  $BC
zDebrisNext               gequ  $BE
zDebrisCam                gequ  $C0

zBombers                  gequ  $C2       ; still to kill, including pending
zBomberDue                gequ  $C4
zBomberEnd                gequ  $C6
zBomberMask               gequ  $C8
zBombMask                 gequ  $CA
zBomberSeed               gequ  $CC
zFrequency                gequ  $CE
zSineBase                 gequ  $D0
zPose                     gequ  $D2
zShade                    gequ  $D4
zBomberArt                gequ  $D6
zBomberTick               gequ  $D8
zBombCount                gequ  $DA
zBombPainted              gequ  $DC
zRangeBomber              gequ  $DE
zRangeBomb                gequ  $E0

zPods                     gequ  $E2
zSwarmers                 gequ  $E4
zPodDue                   gequ  $E6
zSwarmEnd                 gequ  $E8
zSwarmPainted             gequ  $EA
zPodSeed                  gequ  $EC
zPodArt                   gequ  $EE
zPodClock                 gequ  $F0
zGroupCount               gequ  $F2

zBaitDue                  gequ  $F4
zBaitEnd                  gequ  $F6
zBaitPainted              gequ  $F8
zBaitReset                gequ  $FA
zBaitSeed                 gequ  $FC
zSmart                    gequ  $FE

; Byte offsets into clipPtr in tools/mksound.py.
SFX_BOMBERDIE             gequ  0
SFX_CATCH                 gequ  4
SFX_FALL                  gequ  8
SFX_PICKUP                gequ  12
SFX_INBOUND               gequ  16
SFX_LANDERDIE             gequ  20
SFX_LANDERSHOOT           gequ  24
SFX_LASER                 gequ  28
SFX_MUTANTSHOOT           gequ  32
SFX_PLAYERDIE             gequ  36
SFX_SCORETABLE            gequ  40
SFX_START                 gequ  44
SFX_SWARMERSHOOT          gequ  48
SFX_WESSELS               gequ  52
SFX_WORLD                 gequ  56
SFX_THRUST                gequ  60

; Order of the Cocoa sound calls within a play tick. IIgs movement,
; firing and contact passes visit these events in a different order.
CUE_RETURN                gequ  $100
CUE_ENTRY                 gequ  $200
CUE_HUMAN                 gequ  $300
CUE_ENEMY                 gequ  $400
CUE_CATCH                 gequ  $500
CUE_HIT                   gequ  $600
