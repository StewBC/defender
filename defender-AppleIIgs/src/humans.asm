                        copy    src/globals.asm

HUMANS                  START
                        using   VARIABLES

; Run before the landers. Reserved walkers stand still and the carrier
; updates lifted humans. Laser releases start falling on the next tick.
moveHumans              entry
                        inc     zWalkClock
                        lda     zWalkClock
                        cmp     #20
                        bcc     mhStart
                        stz     zWalkClock
mhStart                 ldx     #HUMAN_START
mhNext                  lda     sprTimer,x
                        beq     mhLive
                        dec     sprTimer,x
                        bra     mhSkip
mhLive                  lda     humanState,x
                        beq     mhWalk
                        cmp     #FALLING
                        beq     mhFall
                        cmp     #CARRIED
                        bne     mhSkip
                        jsr     carryHuman
                        bra     mhSkip
mhFall                  jsr     fallHuman
                        bra     mhSkip

mhWalk                  lda     zWalkClock
                        bne     mhSkip
                        jsr     walkHuman
mhSkip                  inx
                        inx
                        cpx     #SPR_END
                        bcc     mhNext
                        rts

; Give each walker its own facing. The private sequence keeps abduction
; and fire rolls independent of changes to the walker destinations.
walkRoll                lda     zWalkSeed
                        xba
                        and     #$FF00
                        clc
                        adc     zWalkSeed
                        asl     a
                        asl     a
                        clc
                        adc     zWalkSeed
                        inc     a
                        sta     zWalkSeed
                        rts

startWalker             entry
                        jsr     walkRoll
                        bmi     whLeft
                        stz     walkFrame,x
                        lda     #1
                        bra     whStart
whLeft                  lda     #8
                        sta     walkFrame,x
                        lda     #-1
whStart                 sta     walkDX,x
; In WCAIs the initial centre is 16 display pixels below the ridge.
                        ldy     sprX,x
                        lda     groundY+1,y
                        and     #255
                        inc     a
                        sta     sprY,x
whReset                 stz     walkSteps,x
                        stz     walkThird,x
                        rts

; Choose a depth below the next waypoint's horizon. The whole sprite
; must fit at the bottom and its centre must stay below the ridge.
whGoal                  lda     #WALK_STRIDE
                        ldy     walkDX,x
                        bpl     whAhead
                        lda     #-WALK_STRIDE
whAhead                 jsr     whWrap
                        tay
                        lda     groundY+1,y
                        and     #255
                        dec     a
                        sta     walkGoal,x
                        lda     #SCREENH-HUMAN_H+1
                        sec
                        sbc     walkGoal,x
                        sta     zTemp00
whRoll                  jsr     walkRoll
                        xba
                        and     #127
                        cmp     zTemp00
                        bcs     whRoll
                        adc     walkGoal,x
                        sta     walkGoal,x
                        lda     #WALK_STRIDE
                        sta     walkSteps,x
                        rts

whWrap                  clc
                        adc     sprX,x
                        bpl     whHigh
                        clc
                        adc     #WORLD_W
whHigh                  cmp     #WORLD_W
                        bcc     whDone
                        sbc     #WORLD_W
whDone                  rts

; WCHuman takes one atlas pixel horizontally and one Cocoa display
; pixel vertically every ten ticks. Carry thirds between steps.
walkHuman               lda     walkSteps,x
                        bne     whMove
                        jsr     whGoal
whMove                  dec     walkSteps,x
                        lda     walkFrame,x
                        eor     #4
                        sta     walkFrame,x
                        lda     walkDX,x
                        jsr     whWrap
                        sta     sprX,x
                        lda     sprY,x
                        cmp     walkGoal,x
                        beq     whClamp
                        bcc     whDown
                        dec     walkThird,x
                        lda     walkThird,x
                        cmp     #-3
                        bne     whClamp
                        dec     sprY,x
                        bra     whWhole
whDown                  inc     walkThird,x
                        lda     walkThird,x
                        cmp     #3
                        bne     whClamp
                        inc     sprY,x
whWhole                 stz     walkThird,x
whClamp                 ldy     sprX,x
                        lda     groundY+1,y
                        and     #255
                        sec
                        sbc     #HUMAN_H/2
                        cmp     sprY,x
                        bcc     whDone
                        beq     whDone
                        sta     sprY,x
                        stz     walkThird,x
                        rts

; Ground at the middle of the three-pixel sprite. The terrain table
; includes the seam copy, so X=2559 samples world column zero.
standingY               ldy     sprX,x
                        lda     groundY+1,y
                        and     #$FF
                        sec
                        sbc     #HUMAN_H
                        rts

; WCHuman falls two Cocoa pixels per tick. At 1x and 60 Hz that's
; one whole pixel every three updates. Keep elapsed time separately
; from world Y so the survival test uses the original 50-tick limit.
fallHuman               inc     fallTicks,x
                        inc     fallPhase,x
                        lda     fallPhase,x
                        cmp     #3
                        bcc     fhCatch
                        stz     fallPhase,x
                        inc     sprY,x

; Test the actual hull, excluding exhaust. Wrap the horizontal
; difference before testing the two half-open sprite rectangles.
fhCatch                 lda     zDeath
                        bne     fhGround
                        lda     sprY,x
                        sec
                        sbc     zShipY
                        clc
                        adc     #HUMAN_H-1
                        cmp     #SHIP_H+HUMAN_H-1
                        bcs     fhGround
                        lda     sprX,x
                        sec
                        sbc     zShipWorld
                        clc
                        adc     #HUMAN_W-1
                        bpl     fhRight
                        clc
                        adc     #WORLD_W
fhRight                 cmp     #WORLD_W
                        bcc     fhCheck
                        sbc     #WORLD_W
fhCheck                 cmp     #SHIP_W+HUMAN_W-1
                        bcs     fhGround
                        lda     #CARRIED
                        sta     humanState,x
                        stz     fallTicks,x
                        lda     #CUE_CATCH+SFX_CATCH
                        jsr     queueCue
                        jsr     awardRescue
                        bra     carryHuman

; Catch wins on the contact tick. Only a short unaided fall scores.
fhGround                jsr     standingY
                        cmp     sprY,x
                        beq     fhLand
                        bcs     fhDone
fhLand                  jsr     whReset
                        lda     fallTicks,x
                        cmp     #FATAL_TICKS
                        bcs     fhLost
                        stz     humanState,x
                        stz     fallTicks,x
                        lda     #CUE_HUMAN+SFX_WESSELS
                        jsr     queueCue
                        lda     #250
                        jmp     showAward
fhDone                  rts
fhLost                  lda     smartActive
                        bne     fhSilent
                        lda     #CUE_HUMAN+SFX_LANDERDIE
                        jsr     queueCue
fhSilent                lda     #LOST
                        sta     humanState,x
                        dec     zHumans
                        rts

; Centre cargo under the hull in world space, independent of facing.
; Landing tests the new column even on a horizontal pass into a slope.
carryHuman              lda     zShipWorld
                        clc
                        adc     #6
                        cmp     #WORLD_W
                        bcc     caPlace
                        sbc     #WORLD_W
caPlace                 sta     sprX,x
                        lda     zShipY
                        clc
                        adc     #SHIP_H
                        sta     sprY,x
                        jsr     standingY
                        cmp     sprY,x
                        beq     caLand
                        bcs     caDone
caLand                  sta     sprY,x
                        jsr     whReset
                        stz     humanState,x
                        lda     #CUE_RETURN+SFX_WESSELS
                        jsr     queueCue
awardRescue             lda     #500
                        jmp     showAward
caDone                  rts
                        END
