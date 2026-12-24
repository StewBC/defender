                        copy    src/globals.asm

SWARM                   START
                        using   VARIABLES

; Outstanding counts survive death. Within a life append eight slots
; per pod, never recycling a burst. Leave all erase records intact.
resetPods               entry
                        lda     zPods
                        ora     zSwarmers
                        beq     rpTime
                        lda     #120
rpTime                  sta     zPodDue
                        ldx     #POD_START
                        stx     zSwarmEnd
rpClear                 stz     landState,x
                        stz     sprTimer,x
                        inx
                        inx
                        cpx     #BAITER_START
                        bcc     rpClear
                        rts

podRoll                 lda     zPodSeed
                        asl     a
                        asl     a
                        clc
                        adc     zPodSeed
                        inc     a
                        sta     zPodSeed
                        xba
                        and     #255
                        rts

; Signed 8.8 pixels per refresh. Pod motion in Cocoa tenths / 6.
podSpeed                dc      i2'-64,-60,-55,-51,-47,-43,-38,-34,-30,-26,-21,-17,-13,-9,-4'
                        dc      i2'0,4,9,13,17,21,26,30,34,38,43,47,51,55,60'
scatterSpeed            dc      i2'-427,-384,-341,-299,-256,-213,-171,-128,-85,-43'
                        dc      i2'0,43,85,128,171,213,256,299,341,384'

rollPod                 jsr     podRoll
                        and     #31
                        cmp     #30
                        bcs     rollPod
                        asl     a
                        tay
                        lda     podSpeed,y
                        rts
rollScatter             jsr     podRoll
                        and     #31
                        cmp     #20
                        bcs     rollScatter
                        asl     a
                        tay
                        lda     scatterSpeed,y
                        rts

; Keep the entry spread clear of the view, at twice the sprite
; height below the top. Positions are always the art's top left.
arrive                  jsr     podRoll
                        asl     a
                        asl     a
                        asl     a
                        clc
                        adc     #SCREENW+24
                        adc     zCamX
                        jsr     wrapX
                        jsr     entrySound
                        lda     #128
                        sta     driftFracX,x
                        sta     driftFracY,x
                        lda     #ARRIVING
                        sta     landState,x
                        lda     #44
                        sta     sprTimer,x
                        rts

spawnPods               lda     #POD_BASE
                        sta     zPodArt
                        lda     #6
                        sta     zPodClock
                        ldx     #POD_START
                        lda     zPods
                        beq     spSurvivors
                        sta     zTemp00
spPod                   jsr     arrive
                        lda     #PLAY_TOP+11
                        sta     sprY,x
                        jsr     rollPod
                        beq     spLeft
                        bmi     spLeft
                        clc
                        adc     #43
                        bra     spSave
spLeft                  sec
                        sbc     #43
spSave                  sta     driftX,x
                        jsr     rollPod
                        sta     driftY,x
                        inx
                        inx
                        dec     zTemp00
                        bne     spPod
spSurvivors             ldx     #SWARM_START
                        lda     zSwarmers
                        beq     spDone
                        sta     zTemp00
spSwarm                 jsr     arrive
                        lda     #PLAY_TOP+6
                        sta     sprY,x
                        stz     driftX,x
                        stz     driftY,x
                        lda     #1
                        sta     swarmFire,x
                        inx
                        inx
                        dec     zTemp00
                        bne     spSwarm
spDone                  stx     zSwarmEnd
                        rts

; Pod death is collected on the next AI pass. The new swarm can
; collide immediately but moves and paints only on the following pass.
openPod                 dec     zPods
                        lda     #1000
                        jsr     addScore
                        lda     smartActive
                        beq     opRelease
opRoll                  jsr     podRoll
                        and     #127
                        cmp     #100
                        bcs     opRoll
                        cmp     #67
                        bcs     opRelease
                        rts
opRelease               lda     zSwarmers
                        clc
                        adc     #8
                        sta     zSwarmers
                        lda     sprX,x
                        inc     a
                        sta     zTemp00
                        lda     sprY,x
                        inc     a
                        sta     zTemp01
                        lda     #8
                        sta     zTemp02
                        phx
                        ldx     zSwarmEnd
opChild                 lda     zTemp00
                        jsr     wrapX
                        lda     zTemp01
                        sta     sprY,x
                        lda     #128
                        sta     driftFracX,x
                        sta     driftFracY,x
                        jsr     rollScatter
                        sta     driftX,x
                        jsr     rollScatter
                        sta     driftY,x
                        jsr     swarmCooldown
                        lda     #NEWBORN
                        sta     landState,x
                        lda     #46
                        sta     sprTimer,x
                        inx
                        inx
                        dec     zTemp02
                        bne     opChild
                        stx     zSwarmEnd
                        plx
                        rts

swarmCooldown           jsr     podRoll
                        and     #127
                        cmp     #120
                        bcs     swarmCooldown
                        adc     #23
                        asl     a
                        sta     swarmFire,x
                        rts

swarmStep               entry
                        lda     zPodDue
                        beq     ssActors
                        dec     zPodDue
                        bne     ssDone
                        jmp     spawnPods
ssActors                ldx     zSwarmEnd
                        cpx     #POD_START
                        beq     ssDone
; Walk backwards so a fresh release cannot take a movement step.
                        lda     zPods
                        beq     ssLoop
                        dec     zPodClock
                        bne     ssLoop
                        lda     #6
                        sta     zPodClock
                        lda     zPodArt
                        clc
                        adc     #4
                        cmp     #SWARM_BASE
                        bcc     ssFrame
                        lda     #POD_BASE
ssFrame                 sta     zPodArt
ssLoop                  dex
                        dex
                        lda     landState,x
                        beq     ssNext
                        cmp     #ARRIVING
                        beq     ssEntry
                        cmp     #EXPLODING
                        beq     ssBurst
                        cmp     #DRIFTING
                        beq     ssMove
                        cmp     #PURSUIT
                        beq     ssChase
                        cmp     #NEWBORN
                        bne     ssScatter
                        inc     landState,x
ssScatter               jsr     scatterStep
                        bra     ssNext
ssChase                 jsr     steer
ssMove                  jsr     moveDrifter
ssNext                  cpx     #POD_START
                        bne     ssLoop
ssDone                  rts
ssEntry                 dec     sprTimer,x
                        bne     ssNext
                        lda     #DRIFTING
                        cpx     #SWARM_START
                        bcc     ssLive
                        lda     #46
                        sta     sprTimer,x
                        lda     #SCATTER
ssLive                  sta     landState,x
                        bra     ssNext
ssBurst                 cpx     #SWARM_START
                        bcs     ssAge
                        lda     podPending-POD_START,x
                        beq     ssAge
                        stz     podPending-POD_START,x
                        jsr     openPod
ssAge                   dec     sprTimer,x
                        bne     ssNext
                        stz     landState,x
                        bra     ssNext

moveDrifter             entry
                        lda     driftX,x
                        clc
                        adc     driftFracX,x
                        pha
                        and     #255
                        sta     driftFracX,x
                        pla
                        jsr     signedStep
                        clc
                        adc     sprX,x
                        jsr     wrapX
                        lda     driftY,x
                        clc
                        adc     driftFracY,x
                        pha
                        and     #255
                        sta     driftFracY,x
                        pla
                        jsr     signedStep
                        clc
                        adc     sprY,x
                        cpx     #BAITER_START
                        bcs     mdSave
                        cpx     #SWARM_START
                        bcc     mdPod
                        cmp     #PLAY_TOP+2
                        bcc     mdBottom
                        cmp     #SCREENH-5
                        bcc     mdSave
                        lda     #PLAY_TOP+2
                        bra     mdSave
mdBottom                lda     #SCREENH-6
                        bra     mdSave
mdPod                   cmp     #PLAY_TOP+4
                        bcc     mdLow
                        cmp     #SCREENH-10
                        bcc     mdSave
                        lda     #PLAY_TOP+4
                        bra     mdSave
mdLow                   lda     #SCREENH-11
mdSave                  sta     sprY,x
                        rts

; One Cocoa tick per pair of updates. Reduce speed by 5/256
; after both half steps, then hand the residual tangent to pursuit.
scatterStep             jsr     moveDrifter
                        dec     sprTimer,x
                        lda     sprTimer,x
                        lsr     a
                        bcs     scDone
                        lda     driftX,x
                        jsr     slowScatter
                        sta     driftX,x
                        lda     driftY,x
                        jsr     slowScatter
                        sta     driftY,x
                        lda     sprTimer,x
                        bne     scDone
                        inc     landState,x
                        lda     driftX,x
                        jsr     tangent
                        sta     swarmVX,x
                        lda     driftY,x
                        jsr     tangent
                        sta     swarmVY,x
scOffset                jsr     podRoll
                        and     #127
                        cmp     #100
                        bcs     scOffset
                        sta     swarmAimY,x
scDone                  rts

tangent                 cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        rts
slowScatter             bpl     slPositive
                        eor     #$FFFF
                        inc     a
                        jsr     slPositive
                        eor     #$FFFF
                        inc     a
                        rts
slPositive              sta     zTemp03
                        asl     a
                        asl     a
                        clc
                        adc     zTemp03
                        adc     #128
                        xba
                        and     #255
                        sta     zTemp04
                        lda     zTemp03
                        sec
                        sbc     zTemp04
                        rts

; Aim past the hull centre on the shorter wrapped route. Re-roll
; horizontal overshoot every 31 Cocoa ticks and shrink vertical error.
steer                   lda     sprTimer,x
                        beq     stTarget
                        dec     sprTimer,x
                        lsr     a
                        bcc     stTick
                        rts
stTarget                jsr     podRoll
                        cmp     #160
                        bcs     stTarget
                        sta     swarmAimX,x
; Multiply by 29/32, rounding down so the last pixels decay too.
                        lda     swarmAimY,x
                        sta     zTemp00
                        asl     a
                        clc
                        adc     zTemp00
                        adc     #31
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        sta     zTemp00
                        lda     swarmAimY,x
                        sec
                        sbc     zTemp00
                        sta     swarmAimY,x
                        lda     #61
                        sta     sprTimer,x
stTick                  lda     swarmVX,x
                        cmp     #$8000
                        bcs     stNegative
                        cmp     #1601
                        bcc     stDirection
                        lda     #1600
                        sta     swarmVX,x
stDirection             cmp     #0
                        beq     stSlow
                        lda     zFacing
                        bra     stMode
stNegative              lda     zFacing
                        eor     #12
                        bra     stMode
stSlow                  lda     #0
stMode                  sta     zTemp05
                        lda     zShipWorld
                        clc
                        adc     #5
                        sec
                        sbc     sprX,x
                        bpl     stRoute
                        clc
                        adc     #WORLD_W
stRoute                 cmp     #WORLD_W/2
                        bcs     stWest
                        clc
                        adc     swarmAimX,x
                        bra     stX
stWest                  sbc     #WORLD_W
                        sec
                        sbc     swarmAimX,x
stX                     ldy     swarmVX,x
                        jsr     cubicStep
                        sta     driftX,x
                        tya
                        sta     swarmVX,x
                        lda     zShipY
                        inc     a
                        sec
                        sbc     sprY,x
                        bcc     stBelow
                        beq     stBelow
                        sbc     swarmAimY,x
                        bra     stY
stBelow                 clc
                        adc     swarmAimY,x
stY                     ldy     swarmVY,x
                        jsr     cubicStep
                        sta     driftY,x
                        tya
                        sta     swarmVY,x
stDone                  rts

; A = signed distance, Y = tangent in eighths of a pixel.
; Approximate eval_cubic at t=.01 or .026. Delta tangent is
; .5*d - 5*v/128 or 1.25*d - 13*v/128. Four times the damping
; term gives the half-tick 8.8 displacement. Use the mean tangent.
; Baiters also use .048 (negative mode), 2.1875*d - 3*v/16.
cubicStep               entry
                        sta     zTemp00
                        lda     zTemp05
                        bmi     cuBait
                        bne     cuFast
                        lda     zTemp00
                        cmp     #$8000
                        ror     a
                        bra     cuForce
cuBait                  lda     zTemp00
                        asl     a
                        clc
                        adc     zTemp00
                        jsr     tangent         ; 3*d/16
                        clc
                        adc     zTemp00
                        clc
                        adc     zTemp00
                        bra     cuForce
cuFast                  lda     zTemp00
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        clc
                        adc     zTemp00
cuForce                 sta     zTemp00
                        tya
                        jsr     halfDelta
                        cmp     #$8000
                        ror     a
                        sta     zTemp01
                        lda     zTemp00
                        sec
                        sbc     zTemp01
                        sta     zTemp01
                        tya
                        clc
                        adc     zTemp01
                        tay
                        lda     zTemp01
                        cmp     #$8000
                        ror     a
                        sta     zTemp01
                        tya
                        sec
                        sbc     zTemp01
                        jsr     halfDelta
                        asl     a
                        rts
; v * 5/64, 13/64 or 3/8. Shift before adding to avoid overflow.
halfDelta               bpl     hdPositive
                        eor     #$FFFF
                        inc     a
                        jsr     hdPositive
                        eor     #$FFFF
                        inc     a
                        rts
hdPositive              lsr     a
                        lsr     a
                        lsr     a
                        sta     zTemp02
                        lda     zTemp05
                        bmi     hdBait
                        lda     zTemp02
                        lsr     a
                        sta     zTemp03
                        lsr     a
                        lsr     a
                        clc
                        adc     zTemp03
                        sta     zTemp03
                        lda     zTemp05
                        beq     hdSlow
                        lda     zTemp02
hdSlow                  clc
                        adc     zTemp03
                        rts

hdBait                  lda     zTemp02
                        asl     a
                        clc
                        adc     zTemp02
                        rts

; Only active enemies can ram. Count down firing on visible ticks,
; including scatter. The normal bolt pool and leading aim are shared.
swarmAttack             entry
                        ldx     #POD_START
saLoop                  cpx     zSwarmEnd
                        bcs     saDone
                        lda     landState,x
                        cmp     #DRIFTING
                        bcc     saNext
                        beq     saPod
                        lda     sprView,x
                        clc
                        adc     #2
                        cmp     #SCREENW
                        bcs     saNext
                        adc     #2
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+4
                        bcs     saFire
                        lda     sprY,x
                        clc
                        adc     #3
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+3
                        bcc     saHit
saFire                  dec     swarmFire,x
                        bne     saNext
                        jsr     swarmCooldown
                        jsr     fireBolt
                        bra     saNext
saPod                   lda     sprView,x
                        clc
                        adc     #6
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+6
                        bcs     saNext
                        lda     sprY,x
                        clc
                        adc     #6
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+6
                        bcs     saNext
saHit                   inc     zHit
                        jsr     destroySwarm
                        lda     #-1
                        sta     burstDX,x
saNext                  inx
                        inx
                        bra     saLoop
saDone                  rts

destroySwarm            entry
                        inc     zBaitReset
                        lda     #EXPLODING
                        sta     landState,x
                        lda     #BURST_TICKS
                        sta     sprTimer,x
                        cpx     #SWARM_START
                        bcs     dsHunter
; Keep the one-shot release separate from the burst clock. A smart
; bomb hits before this AI pass, a ram or laser after it.
                        inc     podPending-POD_START,x
                        rts
dsHunter                dec     zSwarmers
                        lda     #150
                        jmp     addScore

; Join hitTarget's edge scan, preserving its beam bounds.
beamSwarm               entry
                        lda     zTemp01
                        clc
                        adc     #5
                        sta     zTemp07
                        ldx     #POD_START
bsLoop                  cpx     zSwarmEnd
                        bcs     bsDone
                        lda     landState,x
                        cmp     #DRIFTING
                        bcc     bsNext
                        beq     bsPod
                        lda     zTemp02
                        sec
                        sbc     sprY,x
                        cmp     #4
                        bcs     bsNext
                        lda     sprView,x
                        clc
                        adc     #5
                        cmp     zTemp07
                        bcs     bsNext
                        cmp     zTemp00
                        bcc     bsNext
                        beq     bsNext
                        ldy     #11-5
                        bra     bsRank
bsPod                   lda     zTemp02
                        sec
                        sbc     sprY,x
                        cmp     #7
                        bcs     bsNext
                        lda     sprView,x
                        clc
                        adc     #7
                        cmp     zTemp06
                        bcs     bsNext
                        cmp     zTemp00
                        bcc     bsNext
                        beq     bsNext
                        ldy     #11-7
bsRank                  jsr     rankTarget
bsNext                  inx
                        inx
                        bra     bsLoop
bsDone                  rts
                        END
