                        copy    src/globals.asm

BAITER                  START
                        using   VARIABLES

; Baiters are local to one life and never enter the wave roster.
; Leave sprAddress, baitRows and the burst erase lists for the chase.
resetBaiters            entry
                        lda     #BAITER_DELAY
                        sta     zBaitDue
                        stz     zBaitReset
                        ldx     #BAITER_START
                        stx     zBaitEnd
rbSlot                  stz     landState,x
                        stz     sprTimer,x
                        inx
                        inx
                        cpx     #ACTOR_END
                        bcc     rbSlot
                        rts

; Only called during flight, after lander arrivals and before combat.
; WCAIs checks for expiry before collecting the previous tick's kills.
scheduleBaiter          entry
                        dec     zBaitDue
                        bne     btKills
                        jsr     spawnBaiter
                        bra     btReload
btKills                 lda     zBaitReset
                        beq     btDone
btReload                stz     zBaitReset
                        lda     #BAITER_DELAY
                        sta     zBaitDue
btDone                  rts

; Reuse only a retired slot. If all eight are busy skip this attempt.
spawnBaiter             ldx     #BAITER_START
sbFind                  lda     landState,x
                        beq     sbFound
                        inx
                        inx
                        cpx     #ACTOR_END
                        bcc     sbFind
                        rts
sbFound                 cpx     zBaitEnd
                        bcc     sbPlace
                        inc     zBaitEnd
                        inc     zBaitEnd
; Store the top left of the 11x4 cell. Its centre is half a screen
; ahead and a quarter screen above the hull, even above the HUD.
sbPlace                 lda     zShipWorld
                        clc
                        adc     #2
                        ldy     zFacing
                        beq     sbRight
                        sec
                        sbc     #SCREENW/2
                        bra     sbWorld
sbRight                 clc
                        adc     #SCREENW/2
sbWorld                 jsr     wrapX
                        lda     zShipY
                        sec
                        sbc     #49
                        sta     sprY,x
                        lda     #128
                        sta     driftFracX,x
                        sta     driftFracY,x
                        stz     driftX,x
                        stz     driftY,x
                        stz     swarmVX,x
                        stz     swarmVY,x
                        stz     baitAge-BAITER_START,x
                        lda     #BAITER_BASE
                        sta     baitArt-BAITER_START,x
                        lda     #ARRIVING
                        sta     landState,x
                        lda     #44
                        sta     sprTimer,x
                        jsr     baiterFireTime
                        jmp     projectSlot

; Same 0..44 tick window as mutants, with a separate random stream.
baiterFireTime          lda     zBaitSeed
                        asl     a
                        asl     a
                        clc
                        adc     zBaitSeed
                        inc     a
                        sta     zBaitSeed
                        xba
                        and     #63
                        cmp     #45
                        bcs     baiterFireTime
                        inc     a
                        asl     a
                        sta     swarmFire,x
                        rts

moveBaiters             entry
                        ldx     #BAITER_START
mbLoop                  cpx     zBaitEnd
                        bcs     mbDone
                        lda     landState,x
                        beq     mbNext
                        cmp     #INTERCEPT
                        beq     mbMove
                        dec     sprTimer,x
                        bne     mbView
                        cmp     #ARRIVING
                        bne     mbFree
                        lda     #INTERCEPT
                        sta     landState,x
                        bra     mbView
mbFree                  stz     landState,x
                        bra     mbNext
mbMove                  lda     baitAge-BAITER_START,x
                        lsr     a
                        bcs     mbHalf
                        jsr     aimBaiter
mbHalf                  jsr     moveDrifter
                        inc     baitAge-BAITER_START,x
                        lda     baitAge-BAITER_START,x
                        cmp     #6
                        bcc     mbView
                        stz     baitAge-BAITER_START,x
                        lda     baitArt-BAITER_START,x
                        clc
                        adc     #4
                        cmp     #BAITER_BASE+12
                        bcc     mbFrame
                        lda     #BAITER_BASE
mbFrame                 sta     baitArt-BAITER_START,x
mbView                  jsr     projectSlot
                        bra     mbLoop
mbNext                  inx
                        inx
                        bra     mbLoop
mbDone                  rts

; WCBaiter aims a half screen beyond the ship. Use .048 unless
; moving against its facing (.026). Only cap the positive tangent.
aimBaiter               lda     swarmVX,x
                        beq     abFast
                        bmi     abWest
                        cmp     #2134           ; 800 * 8 / 3
                        bcc     abEast
                        lda     #2133
                        sta     swarmVX,x
abEast                  lda     zFacing
                        beq     abFast
                        bra     abSlow
abWest                  lda     zFacing
                        bne     abFast
abSlow                  lda     #1
                        bra     abMode
abFast                  lda     #-1
abMode                  sta     zTemp05
                        lda     zShipWorld
                        clc
                        adc     #2
                        sec
                        sbc     sprX,x
                        bpl     abRoute
                        clc
                        adc     #WORLD_W
abRoute                 cmp     #WORLD_W/2
                        bcs     abLeft
                        adc     #SCREENW/2
                        bra     abX
abLeft                  sbc     #WORLD_W+160
abX                     ldy     swarmVX,x
                        jsr     cubicStep
                        sta     driftX,x
                        tya
                        sta     swarmVX,x
                        lda     zShipY
                        inc     a
                        sec
                        sbc     sprY,x
                        ldy     swarmVY,x
                        jsr     cubicStep
                        sta     driftY,x
                        tya
                        sta     swarmVY,x
                        rts

; Test the whole hull before allowing fire. The 2x2 shot needs both
; rows in the playfield. Above the field freeze the firing clock.
baiterAttack            entry
                        ldx     #BAITER_START
baLoop                  cpx     zBaitEnd
                        bcs     baDone
                        lda     landState,x
                        cmp     #INTERCEPT
                        bne     baNext
                        lda     sprView,x
                        clc
                        adc     #5
                        cmp     #SCREENW
                        bcs     baNext
                        adc     #5
                        sec
                        sbc     zShipX
                        cmp     #SHIP_W+10
                        bcs     baFire
                        lda     sprY,x
                        clc
                        adc     #3
                        sec
                        sbc     zShipY
                        cmp     #SHIP_H+3
                        bcs     baFire
                        inc     zHit
                        jsr     destroyBaiter
                        lda     #-1
                        sta     burstDX,x
                        bra     baNext
baFire                  lda     sprY,x
                        clc
                        adc     #2
                        cmp     #PLAY_TOP
                        bcc     baNext
                        cmp     #SCREENH-1
                        bcs     baNext
                        dec     swarmFire,x
                        bne     baNext
                        jsr     baiterFireTime
                        jsr     fireBolt
baNext                  inx
                        inx
                        bra     baLoop
baDone                  rts

destroyBaiter           entry
                        lda     #EXPLODING
                        sta     landState,x
                        lda     #BURST_TICKS
                        sta     sprTimer,x
                        lda     #200
                        jmp     addScore

beamBaiters             entry
                        ldx     #BAITER_START
                        lda     zTemp01
                        clc
                        adc     #11
                        sta     zTemp07
bbLoop                  cpx     zBaitEnd
                        bcs     bbDone
                        lda     landState,x
                        cmp     #INTERCEPT
                        bne     bbNext
                        lda     zTemp02
                        sec
                        sbc     sprY,x
                        cmp     #4
                        bcs     bbNext
                        lda     sprView,x
                        clc
                        adc     #11
                        cmp     zTemp07
                        bcs     bbNext
                        cmp     zTemp00
                        bcc     bbNext
                        beq     bbNext
                        ldy     #0              ; widest box, 11 pixels
                        jsr     rankTarget
bbNext                  inx
                        inx
                        bra     bbLoop
bbDone                  rts
                        END
