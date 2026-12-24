                        copy    src/globals.asm
                        mcopy   src/macros.asm

COMBAT                  START
                        using   VARIABLES
                        using   GAMEDATA

; A = points for one event. Keep X, Y and the caller's scratch
; intact, including inside the smart bomb and laser scans. Award
; immediately so the same update can still charge a life for a ram.
addScore                entry
                        pha
                        lda     #1
                        sta     hasScored
                        pla
                        clc
                        adc     zScore
                        sta     zScore
                        bcc     asCheck
                        inc     scoreHigh
                        bne     asCheck
; Saturate on 32-bit overflow. The last threshold has already paid.
                        dec     scoreHigh
                        lda     #$FFFF
                        sta     zScore
                        rts
asCheck                 lda     scoreHigh
                        cmp     nextBonus+2
                        bcc     asDone
                        bne     asAward
                        lda     zScore
                        cmp     nextBonus
                        bcc     asDone
asAward                 lda     nextBonus
                        ora     nextBonus+2
                        beq     asDone          ; no higher multiple fits
                        lda     zLives
                        cmp     #$FFFF
                        beq     asBomb
                        inc     zLives
asBomb                  lda     zSmart
                        cmp     #$FFFF
                        beq     asNext
                        inc     zSmart
asNext                  lda     nextBonus
                        clc
                        adc     #BONUS_POINTS
                        sta     nextBonus
                        bcc     asCheck
                        inc     nextBonus+2
                        bne     asCheck
                        stz     nextBonus
asDone                  rts

startGame               entry
                        stz     activePlayer
                        lda     #1
                        sta     newPanels
                        stz     zLastOver
                        stz     turnLeft
                        stz     turnPainted
                        stz     twoPlayer
                        stz     turnDelay
                        stz     zAlive
                        lda     zPressed
                        bit     #IN_START       ; 1 wins a simultaneous press
                        bne     sgSolo
                        and     #IN_TWO
                        beq     sgSolo
                        inc     twoPlayer
sgSolo                  anop
                        stz     zScore
                        stz     scoreHigh
                        lda     #BONUS_POINTS
                        sta     nextBonus
                        stz     nextBonus+2
                        stz     zGameOver
                        stz     zTally
                        stz     zRevealed
                        stz     zShotCycle
                        lda     #3
                        sta     zLives
                        sta     zSmart
                        stz     smartAge
                        stz     smartActive
                        lda     #$B51D
                        sta     jumpSeed
                        stz     zBombers
                        stz     zPods
                        stz     zSwarmers
                        lda     #$8243
                        sta     zPodSeed
                        lda     #$BCD1
                        sta     zBomberSeed
                        lda     #$417B
                        sta     zBaitSeed
                        jsr     waveInit
                        ldx     #HUMAN_START
sgHuman                 lda     firstX-HUMAN_START,x
                        sta     sprX,x
                        stz     humanState,x
                        inx
                        inx
                        cpx     #SPR_END
                        bcc     sgHuman
                        lda     twoPlayer
                        beq     sgPlace
                        ldx     #2
                        jsr     saveTurn
sgPlace                 bra     beginTurn
firstX                  dc      i2'14,174,272,535,987,1226,1504,1760,2130,2390'

; Keep score, lost humans and the surviving enemy count. Leave all
; renderer caches intact until their last old footprints are erased.
respawn                 lda     zAlive
                        clc
                        adc     zPending
                        sta     zPending
                        lda     zMutants
                        sta     zQueuedMutants
; Cocoa INIT_LEVEL announces each two-player turn. INIT_NEW_LEVEL
; resets the scoring flag as well, without a player announcement.
beginTurn               lda     twoPlayer
                        beq     placeShip
                        lda     #120
                        sta     turnLeft
placeShip               stz     hasScored
                        jsr     clearAwards
                        jsr     playerInit
                        stz     zDebris
                        jsr     resetBombers
                        jsr     resetPods
                        jsr     resetBaiters
                        stz     zAlive
                        stz     zSpawnEnd
                        stz     zLanderFrame
                        lda     zWave
                        eor     #$2344
                        sta     zWalkSeed
                        stz     zWalkClock
                        lda     zPending
                        beq     rsReset
                        lda     #120
rsReset                 sta     zArrival
                        ldx     #0
rsLander                stz     landState,x
                        stz     mutantFrame,x
                        stz     landFrac,x
                        stz     landYFrac,x
                        stz     landTarget,x
                        stz     landWait,x
                        inx
                        inx
                        cpx     #HUMAN_START
                        bcc     rsLander
rsHuman                 stz     sprTimer,x
                        lda     humanState,x
                        cmp     #LOST
                        beq     rsNext
                        stz     humanState,x
                        stz     fallTicks,x
                        stz     fallPhase,x
                        jsr     startWalker
rsNext                  inx
                        inx
                        cpx     #SPR_END
                        bcc     rsHuman
                        rts

; Save only what survives a respawn. Count live and pending
; landers together (including mutants). Keep each walker's X
; and whether the walker was lost. Do not save actor slots or
; framebuffer erase records.
saveTurn                lda     zAlive
                        clc
                        adc     zPending
                        sta     savedFleet,x
                        lda     zScore
                        sta     savedScore,x
                        lda     scoreHigh
                        sta     savedHigh,x
                        lda     nextBonus
                        sta     savedBonus,x
                        lda     nextBonus+2
                        sta     savedBonusHi,x
                        lda     zLives
                        sta     savedLives,x
                        lda     zSmart
                        sta     savedSmart,x
                        lda     zWave
                        sta     savedWave,x
                        lda     zMutants
                        sta     savedMutants,x
                        lda     zBombers
                        sta     savedBombers,x
                        lda     zPods
                        sta     savedPods,x
                        lda     zSwarmers
                        sta     savedSwarmers,x
                        lda     zGone
                        sta     savedGone,x
                        lda     zHumans
                        sta     savedHumans,x
                        lda     zRandom
                        sta     savedRandom,x
                        lda     zFireSeed
                        sta     savedFire,x
                        lda     zBomberSeed
                        sta     savedBomberSeed,x
                        lda     zPodSeed
                        sta     savedPodSeed,x
                        lda     zBaitSeed
                        sta     savedBaitSeed,x
                        lda     jumpSeed
                        sta     savedJump,x
                        jsr     humanBase
stHuman                 lda     sprX,x
                        sta     savedX,y
                        lda     humanState,x
                        sta     savedState,y
                        iny
                        iny
                        inx
                        inx
                        cpx     #SPR_END
                        bcc     stHuman
                        rts

humanBase               ldy     #0
                        cpx     #0
                        beq     hbFirst
                        ldy     #SPR_END-HUMAN_START
hbFirst                 ldx     #HUMAN_START
                        rts

switchTurn              ldx     activePlayer
                        jsr     saveTurn
                        lda     activePlayer
                        eor     #2
                        sta     activePlayer
                        tax
                        lda     savedFleet,x
                        sta     zPending
                        lda     savedScore,x
                        sta     zScore
                        lda     savedHigh,x
                        sta     scoreHigh
                        lda     savedBonus,x
                        sta     nextBonus
                        lda     savedBonusHi,x
                        sta     nextBonus+2
                        lda     savedLives,x
                        sta     zLives
                        lda     savedSmart,x
                        sta     zSmart
                        lda     savedWave,x
                        sta     zWave
                        lda     savedMutants,x
                        sta     zMutants
                        lda     savedBombers,x
                        sta     zBombers
                        lda     savedPods,x
                        sta     zPods
                        lda     savedSwarmers,x
                        sta     zSwarmers
                        lda     savedGone,x
                        sta     zGone
                        lda     savedHumans,x
                        sta     zHumans
                        lda     savedRandom,x
                        sta     zRandom
                        lda     savedFire,x
                        sta     zFireSeed
                        lda     savedBomberSeed,x
                        sta     zBomberSeed
                        lda     savedPodSeed,x
                        sta     zPodSeed
                        lda     savedBaitSeed,x
                        sta     zBaitSeed
                        lda     savedJump,x
                        sta     jumpSeed
                        jsr     humanBase
rtHuman                 lda     savedX,y
                        sta     sprX,x
                        lda     savedState,y
                        sta     humanState,x
                        iny
                        iny
                        inx
                        inx
                        cpx     #SPR_END
                        bcc     rtHuman
; The returning player's panel still shows these values. Restore
; the HUD cache before adding any deferred wave bonus.
                        lda     zScore
                        sta     zLastScore
                        lda     scoreHigh
                        sta     lastScoreHigh
                        lda     zLives
                        sta     zLastLives
                        lda     zSmart
                        sta     lastSmart
                        stz     zGameOver
                        stz     zRevealed
                        lda     zMutants
                        sta     zQueuedMutants
                        jsr     beginTurn
                        lda     zPending
                        ora     zBombers
                        ora     zPods
                        ora     zSwarmers
                        bne     rtPlay
; A clear on the fatal update belongs to the returning player. A
; pending planet loss must still run before a zero-survivor tally.
                        lda     zHumans
                        ora     zGone
                        beq     rtPlay
                        jmp     startTally
rtPlay                  jmp     csPlace

; Resolve contact before a laser can remove a rammer. Latch impacts
; for the whole update, then charge exactly one life after laser hits.
combatStep              entry
                        lda     zCamX
                        sta     zOldCam
                        lda     zGone
                        sta     oldGone
                        stz     zHit
                        lda     smartAge
                        beq     csDebris
                        dec     smartAge
csDebris                lda     zDebris
                        beq     csGame
                        dec     zDebris
csGame                  lda     zGameOver
                        beq     csDeath
                        jmp     switchTurn
csDeath                 lda     zDeath
                        beq     csFly
                        dec     zDeath
                        bne     csHold
                        stz     zSparkNext
                        lda     twoPlayer
                        beq     csSolo
                        lda     activePlayer
                        eor     #2
                        tax
                        lda     savedLives,x
                        beq     csSolo
                        lda     zLives
                        beq     csOver
                        jmp     switchTurn
csSolo                  lda     zLives
                        beq     csOver
                        lda     zAlive
                        ora     zPending
                        ora     zBombers
                        ora     zPods
                        ora     zSwarmers
                        beq     csClear
                        jsr     respawn
csPlace                 jsr     moveHumans
                        jsr     projectActors
                        jmp     prepareShots
csOver                  stz     turnLeft
                        lda     #180
                        sta     turnDelay
                        jsr     clearFire
                        jsr     resetBaiters
                        inc     zGameOver
                        jmp     prepareShots
csHold                  jsr     moveHumans
                        jsr     waveStep
                        jsr     prepareShots
                        jsl     planSparks
                        rts
csClear                 lda     zHumans
                        beq     csPlanet
                        jmp     startTally
csFly                   lda     zHyper
                        beq     csCheck
                        jsr     jumpStep
                        bcc     csCheck
                        bra     csPlan
csCheck                 lda     zTally
                        beq     csPlanet
                        jmp     tallyStep
csPlanet                lda     zHumans
                        ora     zGone
                        bne     csActive
                        jsr     losePlanet
csActive                lda     zAlive
                        ora     zPending
                        ora     zBombers
                        ora     zPods
                        ora     zSwarmers
                        beq     clearHold
                        lda     zPressed
                        bit     #IN_SMART
                        beq     csMove
                        jsr     smartBomb
csMove                  jsr     playerStep
                        jsr     moveHumans
                        jsr     waveStep
                        jsr     scheduleBaiter
                        jsr     advanceBolts
                        jsr     attack
                        jsr     baiterAttack
csPlan                  jsr     prepareShots
                        stz     smartActive
                        lda     zHit
                        beq     csLive
                        jmp     beginDeath
csLive                  lda     zHyper
                        beq     csDone
                        jsl     planJump
                        rts
csDone                  rts

; Stop flight on a clear. Let bursts and rescue scores finish with
; the ship held still. A simultaneous death takes precedence above.
clearHold               jsr     engineOff
                        jsr     clearFire
                        stz     zThrust
                        jsr     moveHumans
                        jsr     waveStep
; A final fall can coincide with the last enemy burst. Give the
; loss its next update, then finish the debris before the tally.
                        lda     zDebris
                        ora     awardEnd
                        bne     chWait
                        lda     zHumans
                        ora     zGone
                        beq     chWait
                        ldx     #ACTOR_END-2
chEffects               lda     sprTimer,x
                        beq     chNext
                        cpx     #HUMAN_START
                        bcs     chWait
                        lda     landState,x
                        cmp     #EXPLODING
                        beq     chWait
chNext                  dex
                        dex
                        bpl     chEffects
; Reveal a survivor every four Cocoa ticks. Hold the final count
; (even zero) for two and a half seconds before the next wave.
startTally              stz     turnLeft
                        jsr     resetBaiters
                        stz     zRevealed
                        bra     reveal
tallyStep               dec     zTally
                        bne     chWait
                        lda     zRevealed
                        cmp     zHumans
                        bcc     reveal
                        lda     zWave
                        cmp     #$FFFF
                        beq     nextFleet
                        inc     zWave
nextFleet               jsr     newBombers
                        lda     zBombers
                        dec     a
                        dec     a
                        sta     zPods
                        lda     #LANDERS
                        sta     zPending
                        ldx     zGone
                        beq     tallyPlace
                        sta     zMutants
                        sta     zQueuedMutants
tallyPlace              jsr     placeShip
                        jmp     csPlace
reveal                  lda     zRevealed
                        cmp     zHumans
                        bcs     tallyHold
                        inc     zRevealed
                        lda     #100
                        jsr     addScore
                        lda     zRevealed
                        cmp     zHumans
                        bcs     tallyHold
                        lda     #8
                        bra     tallyTime
tallyHold               lda     #150
tallyTime               sta     zTally
chWait                  jmp     prepareShots

; A separate stream keeps the targeting and movement rolls independent.
; Seven to 126 original ticks, plus the post-decrement firing tick.
resetFire               entry
                        lda     mutantFrame,x
                        bne     rfMutant
rfRoll                  lda     zFireSeed
                        asl     a
                        asl     a
                        clc
                        adc     zFireSeed
                        inc     a
                        sta     zFireSeed
                        xba
                        and     #127
                        cmp     #120
                        bcs     rfRoll
                        adc     #8
                        asl     a
                        sta     landFire,x
                        rts

; Mutants wait zero to 44 Cocoa ticks plus the firing tick.
rfMutant                lda     zFireSeed
                        asl     a
                        asl     a
                        clc
                        adc     zFireSeed
                        inc     a
                        sta     zFireSeed
                        xba
                        and     #63
                        cmp     #45
                        bcs     rfMutant
                        inc     a
                        asl     a
                        sta     landFire,x
                        rts

attack                  ldx     #0
atLoop                  lda     landState,x
                        cmp     #APPROACH
                        bcc     atNext
                        cmp     #EXPLODING
                        beq     atNext
                        lda     sprView,x
                        clc
                        adc     #3
                        cmp     #SCREENW
                        bcs     atNext
; [lander X, X+7) against the 15x6 hull, never the flame.
                        clc
                        adc     #3
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+6
                        bcs     atTimer
                        lda     sprY,x
                        clc
                        adc     #7
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+7
                        bcs     atTimer
                        inc     zHit
                        jsr     destroyEnemy
                        lda     #-1
                        sta     burstDX,x
                        bra     atNext
atTimer                 dec     landFire,x
                        bne     atNext
                        jsr     resetFire
                        jsr     fireBolt
atNext                  inx
                        inx
                        cpx     #HUMAN_START
                        bcc     atLoop
                        jmp     swarmAttack

; WCBullet leads the target by 1.25 seconds. Both centres are in view
; so their screen delta is the shortest world delta even at the seam.
; The projectile then moves in world space with 8 fractional bits.
fireBolt                entry
                        ldy     #0
fbSlot                  lda     boltRange,y
                        beq     fbFree
                        iny
                        iny
                        cpy     #BOLT_END
                        bcc     fbSlot
                        rts
fbFree                  lda     #3
                        cpx     #SWARM_START
                        bcc     fbOrigin
                        lda     #2
                        cpx     #BAITER_START
                        bcc     fbOrigin
                        lda     #5
fbOrigin                sta     zTemp04
                        clc
                        adc     sprX,x
                        cmp     #WORLD_W
                        bcc     fbX
                        sbc     #WORLD_W
fbX                     sta     boltX,y
                        lda     sprY,x
                        cpx     #SWARM_START
                        bcc     fbLow
                        sec
                        sbc     #4
fbLow                   clc
                        adc     #6
                        sta     boltY,y
                        lda     zShipY
                        clc
                        adc     #3
                        sec
                        sbc     boltY,y
                        jsr     aim
                        sta     boltDY,y
                        lda     zShipX
                        clc
                        adc     #7
                        sec
                        sbc     zTemp04
                        sec
                        sbc     sprView,x
                        jsr     aim
                        sta     zTemp02
                        lda     zVelocity
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        clc
                        adc     zTemp02
                        sta     boltDX,y

; Approximate Euclidean speed with max + 3/8 min. Spend a 640/3
; pixel travel budget. Don't allocate a stationary projectile.
                        jsr     magnitude
                        sta     zTemp00
                        lda     boltDY,y
                        jsr     magnitude
                        cmp     zTemp00
                        bcc     fbSmall
                        sta     zTemp01
                        lda     zTemp00
                        bra     fbCost
fbSmall                 pha
                        lda     zTemp00
                        sta     zTemp01
                        pla
fbCost                  lsr     a
                        sta     zTemp00
                        lsr     a
                        clc
                        adc     zTemp00
                        lsr     a
                        clc
                        adc     zTemp01
                        beq     fbDone
                        sta     boltCost,y
                        lda     #128
                        sta     boltFracX,y
                        sta     boltFracY,y
                        lda     #213*256
                        sta     boltRange,y
                        inc     zBolts
                        lda     #CUE_ENEMY+SFX_LANDERSHOOT
                        cpx     #BAITER_START
                        bcs     fbSound
                        cpx     #SWARM_START
                        bcs     fbSwarm
                        ldy     mutantFrame,x
                        beq     fbSound
                        lda     #CUE_ENEMY+SFX_MUTANTSHOOT
                        bra     fbSound
fbSwarm                 lda     #CUE_ENEMY+SFX_SWARMERSHOOT
fbSound                 jmp     queueCue
fbDone                  rts

; 109/32 approximates 256/75 to within half a pixel of the target
; after 75 updates. Use the magnitude so the rounding is symmetric.
aim                     pha
                        jsr     magnitude
                        sta     zTemp00
                        asl     a
                        clc
                        adc     zTemp00
                        sta     zTemp01
                        asl     a
                        asl     a
                        clc
                        adc     zTemp00
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        clc
                        adc     zTemp01
                        sta     zTemp00
                        pla
                        bmi     aimNeg
                        lda     zTemp00
                        rts
aimNeg                  lda     zTemp00
negate                  eor     #$FFFF
                        inc     a
                        rts
magnitude               cmp     #$8000
                        bcs     negate
                        rts

; New shots start travelling on the next update. Project for drawing
; separately, so scrolling away never deletes a shot behind the ship.
advanceBolts            lda     zBolts
                        bne     abStart
                        rts
abStart                 ldx     #BOLT_END-2
abLoop                  lda     boltRange,x
                        beq     abNext
                        sec
                        sbc     boltCost,x
                        bcc     abEnd
                        beq     abEnd
                        sta     boltRange,x
                        lda     boltDY,x
                        clc
                        adc     boltFracY,x
                        pha
                        and     #255
                        sta     boltFracY,x
                        pla
                        jsr     signedStep
                        clc
                        adc     boltY,x
                        cmp     #PLAY_TOP
                        bcc     abEnd
                        cmp     #SCREENH-1
                        bcs     abEnd
                        sta     boltY,x
                        lda     boltDX,x
                        clc
                        adc     boltFracX,x
                        pha
                        and     #255
                        sta     boltFracX,x
                        pla
                        jsr     signedStep
                        clc
                        adc     boltX,x
                        bpl     abRight
                        clc
                        adc     #WORLD_W
abRight                 cmp     #WORLD_W
                        bcc     abStore
                        sbc     #WORLD_W
abStore                 sta     boltX,x
                        sec
                        sbc     zCamX
                        bcs     abView
                        adc     #WORLD_W
abView                  inc     a
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+1
                        bcs     abNext
                        lda     boltY,x
                        inc     a
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+1
                        bcs     abNext
                        inc     zHit
abEnd                   stz     boltRange,x
                        dec     zBolts
abNext                  dex
                        dex
                        bmi     abDone
                        jmp     abLoop
abDone                  rts
signedStep              entry
                        xba
                        and     #255
                        cmp     #128
                        bcc     stDone
                        ora     #$FF00
stDone                  rts

beginDeath              jsr     playDeath
                        jsr     engineOff
                        stz     zHyper
                        dec     zLives
                        lda     #DEATH_TICKS
                        sta     zDeath
                        stz     zVelocity
                        stz     zAccel
                        stz     zSlideSpeed
                        stz     zThrust
                        jsr     clearFire
                        ldx     #HUMAN_START
bdPeople                lda     humanState,x
                        cmp     #CARRIED
                        bne     bdNext
                        lda     #LOST
                        sta     humanState,x
                        dec     zHumans
bdNext                  inx
                        inx
                        cpx     #SPR_END
                        bcc     bdPeople
                        jsl     startSparks
                        rts

clearFire               jsr     clearBombs
                        stz     zBolts
                        ldx     #BOLT_END-2
bdBolt                  stz     boltRange,x
                        dex
                        dex
                        bpl     bdBolt

clearLasers             entry
                        stz     zActiveShots
                        stz     zBeamEnd
                        ldx     #SHOT_END-2
bdLaser                 stz     shotAge,x
                        dex
                        dex
                        bpl     bdLaser
                        rts

                        END
