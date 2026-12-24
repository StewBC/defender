                        copy    src/globals.asm

WAVE                    START
                        using   VARIABLES

; Allocation is monotonic for one life. A kill cannot bring forward
; the next group, reuse its slot or truncate an earlier explosion.
waveInit                entry
                        stz     zGone
                        stz     zDebris
                        stz     zMutants
                        stz     zQueuedMutants
                        lda     #1
                        sta     zWave
                        lda     #LANDERS
                        sta     zPending
                        lda     #12414
                        sta     zRandom
                        lda     #10
                        sta     zHumans
                        lda     #$1234
                        sta     zFireSeed
                        rts

; Surviving mutants enter together with the first group after death.
; Spread a full planetless wave around the world, one sector per slot.
mutantOffset            dc      i2'180,-160,490,-480,810,-800,1130,-1120,650,-640,970,-960,330,-320,1290'
spawnMutant             ldx     zSpawnEnd
                        jsr     rollByte
                        and     #63
                        clc
                        adc     mutantOffset,x
                        clc
                        adc     zShipWorld
                        jsr     wrapX
                        lda     #PLAY_TOP+8
                        sta     sprY,x
                        jsr     initMutant
                        lda     #ARRIVING
                        sta     landState,x
                        lda     #44
                        sta     sprTimer,x
                        inc     zSpawnEnd
                        inc     zSpawnEnd
                        inc     zAlive
                        dec     zPending
                        rts

spawnOffset             dc      i2'125,360,945,-900,-210'
spawnWave               lda     zQueuedMutants
                        beq     swLanders
swMutant                jsr     spawnMutant
                        jsr     entrySound
                        inx
                        inx
                        dec     zQueuedMutants
                        bne     swMutant
                        lda     zPending
                        beq     swDone
; Schedule runs later this update, so lander entry wins a tie.
swLanders               lda     #BAITER_DELAY+1
                        sta     zBaitDue
                        ldx     zSpawnEnd
                        ldy     #0
swNext                  phy
                        jsr     rollByte
                        and     #31
                        clc
                        adc     spawnOffset,y
                        clc
                        adc     zShipWorld
                        jsr     wrapX
                        jsr     entrySound
                        lda     #PLAY_TOP+8
                        sta     sprY,x
                        jsr     chooseCourse
                        jsr     resetFire
                        lda     #ARRIVING
                        sta     landState,x
                        lda     #44
                        sta     sprTimer,x
                        ply
                        inx
                        inx
                        inc     zAlive
                        dec     zPending
                        beq     swDone
                        iny
                        iny
                        cpy     #GROUP_SIZE*2
                        bcc     swNext
                        lda     #GROUP_DELAY
                        sta     zArrival
swDone                  stx     zSpawnEnd
                        rts

; Use the high byte of a 16-bit LCG. Fixed seed for replayable flights.
rollByte                lda     zRandom
                        asl     a
                        asl     a
                        clc
                        adc     zRandom
                        inc     a
                        sta     zRandom
                        xba
                        and     #255
                        rts

; Speeds are in sixths of a pixel per refresh (3x art, 30 -> 60 Hz).
chooseCourse            stz     goalThird,x
                        jsr     rollByte
                        and     #127
                        clc
                        adc     #PLAY_TOP+12
                        sta     landGoal,x
                        jsr     rollByte
                        ldy     #-3
                        cmp     #85
                        bcc     ccSet
                        ldy     #0
                        cmp     #171
                        bcc     ccSet
                        ldy     #3
ccSet                   tya
                        sta     landDX,x
                        lda     #APPROACH
                        sta     landState,x
                        rts

waveStep                entry
                        jsr     bomberStep
                        jsr     swarmStep
                        jsr     moveBaiters
                        ldx     #0
                        cpx     zSpawnEnd
                        beq     wsSchedule
wsNext                  lda     landState,x
                        beq     wsSkip
                        cmp     #ARRIVING
                        beq     wsEntry
                        cmp     #EXPLODING
                        beq     wsBurst
                        cmp     #HUNT
                        beq     wsHunt
                        jsr     flyLander
                        bra     wsSkip
wsHunt                  jsr     flyMutant
                        bra     wsSkip
wsBurst                 dec     sprTimer,x
                        bne     wsSkip
                        stz     landState,x
                        bra     wsSkip
wsEntry                 dec     sprTimer,x
                        bne     wsSkip
                        inc     landState,x
                        lda     mutantFrame,x
                        beq     wsSkip
                        lda     #HUNT
                        sta     landState,x
wsSkip                  inx
                        inx
                        cpx     zSpawnEnd
                        bcc     wsNext
wsSchedule              lda     zArrival
                        beq     wsProject
                        dec     zArrival
                        bne     wsProject
                        jsr     spawnWave

; Signed screen coordinates retain partial sprites through the seam.
; Collision and drawing both use this update's camera and positions.
wsProject               jsr     projectActors
                        lda     zFrame
                        and     #7
                        bne     wsDone
                        lda     zLanderFrame
                        clc
                        adc     #4
                        cmp     #36
                        bcc     wsFrame
                        lda     #0
wsFrame                 sta     zLanderFrame
wsDone                  rts

projectActors           entry
                        ldx     #0
; Baiter slots are above zSwarmEnd. Entering here with one of
; those indices projects just that slot and advances X by two.
projectSlot             entry
wsView                  lda     sprX,x
                        sec
                        sbc     zCamX
                        bcs     wsPositive
                        adc     #WORLD_W
wsPositive              cmp     #WORLD_W/2
                        bcc     wsSave
                        sbc     #WORLD_W
wsSave                  sta     sprView,x
                        inx
                        inx
                        cpx     zSwarmEnd
                        bcc     wsView
                        rts

flyLander               cmp     #HOIST
                        bne     flSearch
                        jmp     liftHuman
flSearch                cmp     #DESCEND
                        beq     goDown
                        cmp     #PATROL
                        beq     patrolStep
                        lda     #3
                        jsr     seekHeight
                        bne     drift
                        inc     landState,x
                        lda     landDX,x
                        bne     flTimer
                        jsr     rollByte
                        and     #2
                        dec     a
                        sta     landDX,x
flTimer                 jsr     resetJitter
                        bra     drift
goDown                  jmp     intercept

; Change the patrol destination at intervals of one to six seconds.
resetJitter             jsr     rollByte
                        cmp     #150
                        bcs     resetJitter
                        asl     a
                        adc     #60
                        sta     sprTimer,x
                        rts
patrolStep              dec     sprTimer,x
                        bne     ptMove
                        jsr     resetJitter
                        jsr     patrolGoal
ptMove                  lda     #3
                        jsr     seekHeight
                        jsr     checkHumans
                        lda     landState,x
                        cmp     #DESCEND
                        beq     dxDone
drift                   lda     landDX,x
moveX                   clc
                        adc     landFrac,x
                        bmi     dxLeft
                        cmp     #6
                        bcc     dxSave
                        sbc     #6
                        sta     landFrac,x
                        lda     sprX,x
                        inc     a
                        bra     wrapX
dxLeft                  clc
                        adc     #6
                        sta     landFrac,x
                        lda     sprX,x
                        dec     a
wrapX                   entry
                        bpl     dxHigh
                        clc
                        adc     #WORLD_W
dxHigh                  cmp     #WORLD_W
                        bcc     dxWorld
                        sbc     #WORLD_W
dxWorld                 sta     sprX,x
dxDone                  rts
dxSave                  sta     landFrac,x
                        rts

; Cocoa's -25..25 display pixels are thirds of an atlas pixel. Carry
; the signed remainder across rolls. Only round for the motion target.
patrolGoal              jsr     rollByte
                        and     #63
                        cmp     #51
                        bcs     patrolGoal
                        sec
                        sbc     #25
                        clc
                        adc     goalThird,x
                        ldy     landGoal,x
ptUp                    cmp     #-1
                        bpl     ptDown
                        dey
                        clc
                        adc     #3
                        bra     ptUp
ptDown                  cmp     #2
                        bmi     ptGoal
                        iny
                        sbc     #3
                        bra     ptDown
ptGoal                  sta     goalThird,x
                        tya
                        cmp     #PLAY_TOP
                        bcc     ptTop
                        bne     ptLow
                        ldy     goalThird,x
                        bpl     ptSave
ptTop                   lda     #PLAY_TOP
                        bra     ptLimit
ptLow                   cmp     #SCREENH-8
                        bcc     ptSave
                        bne     ptBottom
                        ldy     goalThird,x
                        bmi     ptSave
ptBottom                lda     #SCREENH-8
ptLimit                 stz     goalThird,x
ptSave                  sta     landGoal,x
                        rts

; Z set on arrival. Integrate magnitude so both directions take the
; same time, including the slower two-thirds descent.
seekHeight              sta     zTemp00
                        lda     sprY,x
                        cmp     landGoal,x
                        beq     shDone
                        lda     landYFrac,x
                        clc
                        adc     zTemp00
                        cmp     #6
                        bcc     shSave
                        sbc     #6
                        sta     landYFrac,x
                        lda     sprY,x
                        cmp     landGoal,x
                        bcc     shDown
                        dec     sprY,x
                        bra     shCheck
shDown                  inc     sprY,x
shCheck                 lda     sprY,x
                        cmp     landGoal,x
shDone                  rts
shSave                  sta     landYFrac,x
                        lda     #1
                        rts

; Test the vertical search beam against all walking humans. A difference
; of at most four pixels between centres overlaps the 7 and 3 wide boxes.
checkHumans             lda     landWait,x
                        beq     chStart
                        dec     landWait,x
                        rts
chStart                 ldy     #HUMAN_START
chNext                  lda     humanState,y
                        bne     chSkip
                        jsr     centreDelta
                        clc
                        adc     #4
                        cmp     #9
                        bcc     chRoll
chSkip                  iny
                        iny
                        cpy     #SPR_END
                        bcc     chNext
                        rts
; Reserve the walker before the next lander searches.
chRoll                  lda     #36
                        sta     landWait,x
                        jsr     rollByte
                        cmp     #154
                        bcs     chDone
                        tya
                        sta     landTarget,x
                        lda     #SELECTED
                        sta     humanState,y
                        inc     landState,x
chDone                  rts

; Signed, shortest distance from human centre to lander centre.
centreDelta             lda     sprX,x
                        sec
                        sbc     sprX,y
                        clc
                        adc     #2
                        bpl     cdRight
                        clc
                        adc     #WORLD_W
cdRight                 cmp     #WORLD_W/2
                        bcc     cdDone
                        sbc     #WORLD_W
cdDone                  cmp     #0              ; sign and zero of the delta
                        rts

; Align centres at 1/6 px per update and descend at 2/6.
intercept               ldy     landTarget,x
                        lda     sprY,y
                        sec
                        sbc     #8
                        sta     landGoal,x
                        lda     #2
                        jsr     seekHeight
                        php
                        jsr     centreDelta
                        beq     icAligned
                        bmi     icRight
                        plp
                        lda     #-1
                        jmp     moveX
icRight                 plp
                        lda     #1
                        jmp     moveX
icAligned               plp
                        bne     icDone
                        lda     #CUE_ENEMY+SFX_PICKUP
                        jsr     queueCue
                        lda     #HOIST
                        sta     landState,x
                        stz     landYFrac,x
icDone                  rts

; A hit before the first pixel of ascent frees a standing walker.
; Once airborne, the human stays directly below the carrier.
liftHuman               ldy     landTarget,x
                        lda     sprY,x
                        cmp     #PLAY_TOP
                        beq     lhEscape
                        inc     landYFrac,x
                        lda     landYFrac,x
                        cmp     #2
                        bcc     lhDone
                        stz     landYFrac,x
                        dec     sprY,x
                        lda     sprY,x
                        clc
                        adc     #8
                        sta     sprY,y
                        lda     #LIFTED
                        sta     humanState,y
lhDone                  rts

; Keep the same slot, count, position and outstanding erase record.
lhEscape                lda     #LOST
                        sta     humanState,y
                        dec     zHumans
convertLander           inc     zMutants
initMutant              lda     #HUNT
                        sta     landState,x
                        lda     #MUTANT_BASE
                        sta     mutantFrame,x
                        stz     landTarget,x
                        stz     landFrac,x
                        stz     landYFrac,x
                        stz     sprTimer,x
                        jmp     resetFire

; The next play update after losing the last human breaks the planet.
; Arriving landers also convert in place. Dead slots stay dead. Only
; pending landers arrive early, leaving queued mutants on their clock.
losePlanet              entry
                        jsr     playWorld
                        inc     zGone
                        jsr     breakGround
                        ldx     #0
lpLoop                  cpx     zSpawnEnd
                        bcs     lpPending
                        lda     landState,x
                        beq     lpNext
                        cmp     #EXPLODING
                        beq     lpNext
                        lda     mutantFrame,x
                        bne     lpNext
                        jsr     convertLander
lpNext                  inx
                        inx
                        bra     lpLoop
lpPending               lda     zPending
                        cmp     zQueuedMutants
                        beq     lpDone
                        inc     zMutants
                        jsr     spawnMutant
                        bra     lpPending
lpDone                  lda     zPending
                        bne     lpReturn
                        stz     zArrival
lpReturn                rts

; WCMutant alternates the plain view with each of five views. Use
; per-slot age, four refreshes per view and two per random Y roll.
mutantViews             dc      i2'0,0,4,0,8,0,12,0,16,0'
flyMutant               lda     sprTimer,x
                        cmp     #40
                        bcc     fmAge
                        stz     sprTimer,x
                        lda     #0
fmAge                   inc     sprTimer,x
                        lsr     a
                        and     #$FFFE
                        tay
                        lda     mutantViews,y
                        clc
                        adc     #MUTANT_BASE
                        sta     mutantFrame,x
; Shortest signed distance between centres. At 3x, Cocoa's two
; unscaled hull widths amount to ten pixels on the IIgs.
                        lda     zShipWorld
                        clc
                        adc     #4
                        sec
                        sbc     sprX,x
                        bpl     fmRight
                        clc
                        adc     #WORLD_W
fmRight                 cmp     #WORLD_W/2
                        bcc     fmDelta
                        sbc     #WORLD_W
fmDelta                 pha
                        clc
                        adc     #10
                        cmp     #21
                        bcs     fmFar
                        lda     zShipY
                        sec
                        sbc     #2
                        cmp     #PLAY_TOP
                        bcs     fmGoal
                        lda     #PLAY_TOP
fmGoal                  sta     landGoal,x
                        lda     #5
                        jsr     seekHeight
                        bra     fmX
fmFar                   jsr     wanderY
fmX                     pla
                        beq     fmStop
                        bmi     fmLeft
                        lda     #5
                        jmp     moveX
fmLeft                  lda     #-5
                        jmp     moveX
fmStop                  stz     landFrac,x
                        rts

; Distant mutants drift toward the ship at 1/6 plus a random
; -5/6, 0 or +5/6. Wrap vertically within whole sprite bounds.
wanderY                 lda     sprTimer,x
                        lsr     a
                        bcc     wyDrift
                        jsr     rollByte
                        ldy     #-5
                        cmp     #85
                        bcc     wyRoll
                        ldy     #0
                        cmp     #171
                        bcc     wyRoll
                        ldy     #5
wyRoll                  tya
                        sta     landDX,x
wyDrift                 lda     sprY,x
                        clc
                        adc     #2
                        cmp     zShipY
                        lda     landDX,x
                        bcs     wyUp
                        inc     a
                        bra     wyStep
wyUp                    dec     a
wyStep                  clc
                        adc     landYFrac,x
                        bmi     wyNegative
                        cmp     #6
                        bcc     wySave
                        sbc     #6
                        sta     landYFrac,x
                        inc     sprY,x
                        lda     sprY,x
                        cmp     #SCREENH-7
                        bcc     wyDone
                        lda     #PLAY_TOP
                        bra     wyWrap
wyNegative              clc
                        adc     #6
                        sta     landYFrac,x
                        dec     sprY,x
                        lda     sprY,x
                        cmp     #PLAY_TOP
                        bcs     wyDone
                        lda     #SCREENH-8
wyWrap                  sta     sprY,x
wyDone                  rts
wySave                  sta     landYFrac,x
                        rts

releaseHuman            ldy     landTarget,x
                        beq     rhDone
                        stz     landTarget,x
                        lda     humanState,y
                        cmp     #LIFTED
                        bne     rhFree
                        lda     #0
                        sta     fallTicks,y
                        sta     fallPhase,y
                        lda     #FALLING
                        bra     rhSave
rhFree                  lda     #WALKING
rhSave                  sta     humanState,y
rhDone                  rts

; Humans enter the Cocoa AI list first. Keep them first on edge ties.
; Rank the first collision edge along the beam, including clipped boxes.
; The beam covers [zTemp00,zTemp01).
hitTarget               entry
                        lda     shotY,x
                        sta     zTemp02
                        lda     #-1
                        sta     zTemp03
; Right edge must be above beam left and below beam right + width.
                        lda     zTemp01
                        clc
                        adc     #HUMAN_W
                        sta     zTemp05
                        adc     #7-HUMAN_W
                        sta     zTemp06
                        ldx     #HUMAN_START
htLoop                  lda     zTemp02
                        sec
                        sbc     sprY,x
                        cmp     #8
                        bcs     htNext
                        cpx     #HUMAN_START
                        bcs     htHuman
                        lda     landState,x
                        cmp     #APPROACH
                        bcc     htNext
                        cmp     #EXPLODING
                        beq     htNext
                        lda     sprView,x
                        clc
                        adc     #7
                        cmp     zTemp06
                        bcs     htNext
                        cmp     zTemp00
                        bcc     htNext
                        beq     htNext
                        ldy     #11-7
                        bra     htCompare
htHuman                 lda     humanState,x
                        cmp     #LOST
                        beq     htNext
                        lda     sprView,x
                        clc
                        adc     #HUMAN_W
                        cmp     zTemp05
                        bcs     htNext
                        cmp     zTemp00
                        bcc     htNext
                        beq     htNext
                        ldy     #11-HUMAN_W
htCompare               jsr     rankTarget
htNext                  inx
                        inx
                        cpx     #HUMAN_START
                        beq     htPick
                        cpx     #SPR_END
                        bcc     htLoop
                        jsr     beamBombers
                        jsr     beamSwarm
                        jsr     beamBaiters
                        ldx     #0
                        jmp     htLoop
htPick                  ldx     zTemp03
                        bmi     htMiss
                        jsr     hitSound
                        cpx     #BOMBER_START
                        bcc     htRegular
                        cpx     #POD_START
                        bcc     htBomber
                        cpx     #BAITER_START
                        bcc     htSwarm
                        jsr     destroyBaiter
                        bra     htBurst
htSwarm                 jsr     destroySwarm
                        bra     htBurst
htBomber                jsr     destroyBomber
                        bra     htBurst
htRegular               cpx     #HUMAN_START
                        bcs     htKill
                        jsr     destroyEnemy
htBurst                 jsr     scatterBurst
                        bra     htConsume
htKill                  jsr     shootHuman
htConsume               ldx     zShotSlot
                        stz     shotAge,x
                        dec     zActiveShots
                        sec
                        rts
htMiss                  ldx     zShotSlot
                        clc
                        rts

; A = exclusive right edge, Y = 11 minus box width. Going right,
; compare left edges biased by 11 for unsigned comparisons at X < 0.
; Going left, all overlapping right edges are positive. Keep first tie.
rankTarget              entry
                        bit     zShotDX
                        bmi     htRank
                        sty     zShotInk        ; ink is assigned only on a miss
                        clc
                        adc     zShotInk
htRank                  ldy     zTemp03
                        bmi     htBest
                        ldy     zShotDX
                        bmi     htReverse
                        cmp     zTemp04
                        bcs     htReturn
                        bra     htBest
htReverse               cmp     zTemp04
                        bcc     htReturn
                        beq     htReturn
htBest                  sta     zTemp04
                        stx     zTemp03
htReturn                rts

; One private random velocity for the whole cloud. Each component
; selects a ten-tick row of offsets from -5 through +5 Cocoa pixels.
burstSeed               dc      i2'$D357'
burstRows               dc      i2'0,20,40,60,80,100,120,140,160,180,200'
scatterBurst            entry
                        jsr     burstRoll
                        sta     burstDX,x
                        jsr     burstRoll
                        sta     burstDY,x
                        rts
burstRoll               lda     burstSeed
                        xba
                        and     #$FF00
                        clc
                        adc     burstSeed
                        asl     a
                        asl     a
                        clc
                        adc     burstSeed
                        inc     a
                        sta     burstSeed
                        xba
                        and     #30
                        cmp     #22
                        bcs     burstRoll
                        tay
                        lda     burstRows,y
                        rts

; Mark lost before testing another beam. A surviving abductor needs
; a new course, never a fall or a second loss at the ceiling.
shootHuman              lda     #LOST
                        sta     humanState,x
                        dec     zHumans
                        lda     #HUMAN_BURST
                        sta     sprTimer,x
                        txa
                        ldx     #HUMAN_START-2
shOwner                 cmp     landTarget,x
                        beq     shDetach
                        dex
                        dex
                        bpl     shOwner
                        rts
shDetach                stz     landTarget,x
                        stz     landWait,x
                        jsr     chooseCourse
                        jmp     resetFire

; Ramming awards the same kill as a laser and releases any passenger.
destroyEnemy            entry
                        jsr     releaseHuman
                        lda     mutantFrame,x
                        beq     deBurst
                        dec     zMutants
deBurst                 inc     zBaitReset
                        lda     #EXPLODING
                        sta     landState,x
                        lda     #BURST_TICKS
                        sta     sprTimer,x
                        dec     zAlive
                        lda     #150
                        jmp     addScore
                        END
