                        copy    src/globals.asm

SPECIAL                 START
                        using   VARIABLES

; Sweep before movement. Test the pivot in the old camera, including
; arrivals and newly converted mutants whose views may be out of date.
smartBomb               entry
                        lda     zSmart
                        bne     smUse
                        rts
smUse                   dec     zSmart
                        inc     smartActive
                        ldx     #0
smLoop                  cpx     #HUMAN_START
                        bne     smState
                        ldx     #BOMBER_START
smState                 lda     landState,x
                        beq     smNext
                        cmp     #EXPLODING
                        beq     smNext
                        cpx     #BOMBER_START
                        bcc     smWide
                        cpx     #POD_START
                        bcs     smPod
                        lda     bomberX,x
                        bra     smView
smPod                   cpx     #SWARM_START
                        bcc     smWide
                        lda     #2
                        cpx     #BAITER_START
                        bcc     smOffset
; A baiter can enter entirely above the field.
                        lda     sprY,x
                        clc
                        adc     #2
                        cmp     #PLAY_TOP
                        bcc     smNext
                        cmp     #SCREENH
                        bcs     smNext
                        lda     #5
                        bra     smOffset
smWide                  lda     #3
smOffset                clc
                        adc     sprX,x
smView                  sec
                        sbc     zCamX
                        bcs     smRight
                        adc     #WORLD_W
smRight                 cmp     #WORLD_W
                        bcc     smCheck
                        sbc     #WORLD_W
smCheck                 cmp     #SCREENW
                        bcs     smNext
                        cpx     #BOMBER_START
                        bcs     smFleet
                        jsr     destroyEnemy
                        bra     smBurst
smFleet                 cpx     #POD_START
                        bcs     smDrift
                        jsr     destroyBomber
                        bra     smBurst
smDrift                 cpx     #BAITER_START
                        bcs     smBait
                        jsr     destroySwarm
                        bra     smBurst
smBait                  jsr     destroyBaiter
; Count one plus the number of kills. Compensate for this AI pass.
smBurst                 jsr     scatterBurst
                        inc     smartActive
                        inc     sprTimer,x
smNext                  inx
                        inx
                        cpx     #ACTOR_END
                        bcs     smDone
                        jmp     smLoop
; Above eight simultaneous kills, sample every second, fourth or
; eighth fragment. Preserve the full lifetime and every actor range.
smDone                  lda     smartActive
                        cmp     #2
                        bcc     smReturn
                        lda     #SFX_LANDERDIE
                        jsr     playEffect
                        lda     smartActive
                        cmp     #10
                        bcc     smReturn
                        ldx     #4
                        cmp     #18
                        bcc     smDensity
                        ldx     #8
                        cmp     #34
                        bcc     smDensity
                        ldx     #16
smDensity               lda     smartAge
                        beq     smSave
                        cpx     smartStride
                        bcc     smTime
smSave                  stx     smartStride
smTime                  lda     #BURST_TICKS
                        sta     smartAge
smReturn                rts

; Independent stream. Rejection sampling keeps the camera, height and
; survival roll in range without biasing the first part of the world.
jumpRoll                lda     jumpSeed
                        xba
                        and     #$FF00
                        sta     zTemp00
                        lda     jumpSeed
                        asl     a
                        asl     a
                        clc
                        adc     jumpSeed
                        clc
                        adc     zTemp00         ; seed * 261 + 1
                        inc     a
                        sta     jumpSeed
                        rts

; playerStep already handled reverse. Return the wrapped world X to
; its normal camera and star projection, bypassing thrust and slide.
startJump               entry
                        inc     zHyper
                        lda     jumpSeed
                        eor     zFrame          ; vary jumps with key timing
                        sta     jumpSeed
                        stz     zWorldFrac
                        stz     zVelocity
                        stz     zAccel
                        stz     zSlideSpeed
                        stz     zThrust
                        lda     #SHIP_RIGHT_X
                        ldx     zFacing
                        beq     sjAnchor
                        lda     #SHIP_LEFT_X
sjAnchor                sta     zShipX
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        sta     zSlide
sjCamera                jsr     jumpRoll
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        cmp     #WORLD_W
                        bcs     sjCamera
                        adc     zShipX
                        cmp     #WORLD_W
                        bcc     sjWorld
                        sbc     #WORLD_W
sjWorld                 pha
sjY                     jsr     jumpRoll
                        xba
                        and     #255
                        cmp     #SCREENH-PLAY_TOP-SHIP_H-SHIP_H
                        bcs     sjY
                        adc     #PLAY_TOP+SHIP_H
                        sta     zShipY
                        pla
                        rts

; After the jump update, only age assemblies, explosions and debris.
; Never count down a patrol, mutant age, scatter timer or projectile.
; Return carry set while waiting or on failure, clear to resume play.
jumpStep                entry
                        ldy     zDebris
                        ldx     #ACTOR_END-2
jhLoop                  cpx     #BOMBER_START
                        bcs     jhEnemy
                        cpx     #HUMAN_START
                        bcc     jhEnemy
                        lda     sprTimer,x
                        beq     jhNext
                        dec     sprTimer,x
                        bra     jhBusy
jhEnemy                 lda     landState,x
                        cmp     #EXPLODING
                        bne     jhEntry
                        dec     sprTimer,x
                        bne     jhBusy
                        stz     landState,x
                        bra     jhBusy
jhEntry                 cmp     #ARRIVING
                        bne     jhNext
                        dec     sprTimer,x
                        bne     jhBusy
                        lda     #INTERCEPT
                        cpx     #BAITER_START
                        bcs     jhLive
                        cpx     #SWARM_START
                        bcc     jhPod
                        lda     #46
                        sta     sprTimer,x
                        lda     #SCATTER
                        bra     jhLive
jhPod                   lda     #DRIFTING
                        cpx     #POD_START
                        bcs     jhLive
                        cpx     #BOMBER_START
                        bcc     jhLander
                        lda     #44
                        sta     zBomberTick
                        lda     #FLYING
                        bra     jhLive
jhLander                lda     #APPROACH
                        ldy     mutantFrame,x
                        beq     jhLive
                        lda     #HUNT
jhLive                  sta     landState,x
jhBusy                  ldy     #1
jhNext                  dex
                        dex
                        bpl     jhLoop
                        lda     zHyper
                        cmp     #HYPER_TICKS
                        bcc     jhAdvance
                        cpy     #0
                        beq     jhReturn
                        cmp     #HYPER_TICKS+1
                        bcs     jhHold
jhAdvance               inc     zHyper
jhHold                  sec
                        rts
jhReturn                stz     zHyper
jhRoll                  jsr     jumpRoll
                        xba
                        and     #127
                        cmp     #100
                        bcs     jhRoll
                        cmp     #67
                        bcc     jhSuccess
                        inc     zHit
jhSuccess               rts
                        END
