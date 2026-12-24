                        copy    src/globals.asm
                        mcopy   src/macros.asm

LASER                   START
                        using   GAMEDATA
                        using   VARIABLES

; Like WCLaser, shots travel in view coordinates even during a flip.
; Two 60 Hz refreshes per pose. With a 72-pixel final beam, the tail
; travels 153 pixels right or 168 left in 17 moves from the usual noses.
; Round to 9 and 10 pixels per move and land the last tip on the edge,
; including the small overshoot of the ship's slide after a reversal.
BEAM_WIDTH              equ     72
SHOT_LIFE               equ     18
stepShots               entry
                        ldx     #SHOT_END-2
ssNext                  lda     shotAge,x
                        beq     ssSkip
                        cmp     #SHOT_LIFE
                        bcc     ssMove
                        stz     shotAge,x
                        dec     zActiveShots
                        bra     ssSkip
ssMove                  inc     shotAge,x
                        lda     shotAge,x
                        cmp     #SHOT_LIFE
                        bne     ssTravel
; Shots fired during the slide may already have reached the edge.
; Let those keep travelling offscreen without pulling the beam back.
                        lda     shotDX,x
                        bmi     ssEndLeft
                        lda     shotX,x
                        cmp     #SCREENW-BEAM_WIDTH
                        bcs     ssTravel
                        lda     #SCREENW-BEAM_WIDTH
                        bra     ssStore
ssEndLeft               lda     shotX,x
                        cmp     #BEAM_WIDTH+1
                        bmi     ssTravel        ; tail may be left of zero
                        lda     #BEAM_WIDTH
                        bra     ssStore
ssTravel                lda     shotX,x
                        clc
                        adc     shotDX,x
ssStore                 sta     shotX,x
ssSkip                  dex
                        dex
                        bpl     ssNext
                        lda     zPressed
                        bit     #IN_FIRE
                        beq     ssDone
                        ldx     #0
ssFree                  lda     shotAge,x
                        beq     ssStart
                        inx
                        inx
                        cpx     #SHOT_END
                        bcc     ssFree
ssDone                  rts
ssStart                 jsr     playLaser
                        inc     zActiveShots
                        inc     shotAge,x
                        lda     zShipY
                        clc
                        adc     #4
                        sta     shotY,x
                        lda     zShipX
                        ldy     zFacing
                        bne     ssLeft
                        clc
                        adc     #SHIP_W
                        ldy     #9
                        bra     ssNose
ssLeft                  ldy     #-10
ssNose                  sta     shotX,x
                        tya
                        sta     shotDX,x
                        inc     zShotCycle
                        lda     zShotCycle
                        cmp     #28
                        bcc     ssColor
                        stz     zShotCycle
                        lda     #0
ssColor                 lsr     a
                        and     #$FFFE
                        sta     shotColor,x
                        rts

; The previous byte range survives expiry, clipping and immediate reuse.
; Hull and laser ranges share a group. Consumed records become zero.
eraseShots              entry
                        ldy     #SHOT_END-2
esNext                  lda     shotAddress,y
                        beq     esSkip
                        tax
                        lda     shotLength,y
                        lsr     a
                        sta     zTemp00
                        lda     #0
                        sta     shotAddress,y
                        bcc     esWords
                        short   m
                        sta     SCREEN_ROW_BASE,x
                        long    m
                        inx
esWords                 lda     zTemp00
                        beq     esSkip
                        lda     #0
esLoop                  sta     SCREEN_ROW_BASE,x
                        inx
                        inx
                        dec     zTemp00
                        bne     esLoop
esSkip                  dey
                        dey
                        bpl     esNext
                        rts

; Pairs of half-open pixel runs. These are the NeXT beam_scales at 1x,
; with touching runs coalesced. Each row ends in a two-pixel white tip.
; The first word gives total width, the last pair is marked by -1.
beamOffset              dc      i2'0,22,56,94,132,170,208,208,208'
beamRuns                dc      i2'13,0,3,5,6,7,11,11,13,-1,-1'
                        dc      i2'23,0,1,2,3,4,6,7,8,9,11,12,21,21,23,-1,-1'
                        dc      i2'44,0,3,6,9,12,17,21,24,25,26,27,28,30,42,42,44,-1,-1'
                        dc      i2'39,0,2,3,5,6,8,11,13,14,15,16,18,20,37,37,39,-1,-1'
                        dc      i2'53,0,3,5,8,10,14,18,20,22,24,25,28,30,51,51,53,-1,-1'
                        dc      i2'63,0,3,6,9,12,17,21,24,26,28,30,33,36,61,61,63,-1,-1'
                        dc      i2'72,0,4,7,11,14,19,25,28,30,33,35,38,41,70,70,72,-1,-1'
shotInks                dc      i2'$2222,$7777,$5555,$3333,$6666,$4444,$1111,$2222'

; Build masked words before grouping the playfield. Keep the previous
; erase records live until the beam has passed both the old and new Y.
prepareShots            entry
                        stz     zBeamEnd
                        lda     zFloor
                        sta     zOldFloor
                        lda     zCeiling
                        sta     zOldCeiling
                        lda     zShipY
                        sta     zCeiling
                        clc
                        adc     #SHIP_H
                        sta     zFloor
                        ldx     #SHOT_END-2
dsLoop                  stz     nextAddress,x
                        lda     shotAge,x
                        beq     dsSkip
                        stx     zShotSlot
                        jsr     planBeam
                        ldx     zShotSlot
dsSkip                  dex
                        dex
                        bpl     dsLoop
dsDone                  rts

planBeam                dec     a
                        and     #$FFFE
                        tay
                        sty     zShotStep
                        lda     beamOffset,y
                        tay
                        sty     zShotRun
                        lda     shotY,x
                        cmp     zCeiling
                        bcs     dbBottom
                        sta     zCeiling
dbBottom                cmp     zFloor
                        bcc     dbRow
                        inc     a
                        sta     zFloor
                        dec     a
dbRow                   asl     a
                        tay
                        lda     dt_rows,y
                        sta     zShotRow
                        lda     shotX,x
                        sta     zShotOrigin
                        ldy     zShotRun
                        lda     shotDX,x
                        sta     zShotDX
                        bmi     dbLeft
                        lda     zShotOrigin
                        clc
                        adc     beamRuns,y
                        sta     zTemp01
                        lda     zShotOrigin
                        bra     dbRange
dbLeft                  lda     zShotOrigin
                        sta     zTemp01
                        sec
                        sbc     beamRuns,y

; Clip the outgoing rectangle before converting to byte addresses.
dbRange                 bpl     dbLow
                        lda     #0
dbLow                   cmp     #SCREENW
                        bcs     dbOut
                        sta     zTemp00
                        lda     zTemp01
                        bmi     dbOut
                        beq     dbOut
                        cmp     #SCREENW
                        bcc     dbHigh
                        lda     #SCREENW
dbHigh                  sta     zTemp01
                        jsr     hitTarget
                        bcs     dbOut
                        lsr     zTemp00
                        lda     zTemp01
                        inc     a
                        lsr     a
                        sec
                        sbc     zTemp00
                        sta     nextLength,x
                        lda     zTemp00
                        clc
                        adc     zShotRow
                        sta     nextAddress,x
                        ldy     shotColor,x
                        lda     zShotStep
                        cmp     #12
                        bcc     dbInk
                        iny
                        iny
dbInk                   lda     shotInks,y
                        sta     zShotInk
                        ldy     zShotRun
                        bra     dbPair
dbOut                   rts

dbNext                  iny
                        iny
                        iny
                        iny
dbPair                  lda     beamRuns+2,y
                        bmi     dbOut
                        lda     beamRuns+6,y
                        bpl     dbNormal
                        lda     #$1111
                        ldx     zShotStep
                        cpx     #14
                        bcc     dbTip
                        lda     #$9999
                        cpx     #16
                        bcc     dbTip
                        lda     #$CCCC
dbTip                   sta     zShotInk
dbNormal                lda     zShotDX
                        bmi     dbMirror
                        lda     zShotOrigin
                        clc
                        adc     beamRuns+2,y
                        sta     zTemp00
                        lda     zShotOrigin
                        clc
                        adc     beamRuns+4,y
                        cmp     #SCREENW
                        bcc     dbWithin
                        lda     #SCREENW
dbWithin                sta     zTemp01
                        lda     zTemp00
                        cmp     #SCREENW
                        bcs     dbOut
                        bra     dbSpan
dbMirror                lda     zShotOrigin
                        sec
                        sbc     beamRuns+2,y
                        beq     dbOut
                        bmi     dbOut
                        sta     zTemp01
                        lda     zShotOrigin
                        sec
                        sbc     beamRuns+4,y
                        bpl     dbSpan
                        lda     #0
dbSpan                  jsr     queueRun
                        bra     dbNext

; [A, zTemp01) was clipped before dispatch. Align four pixels at a
; time so the word containing pixel 319 stays wholly on this row.
startMask               dc      i2'$FFFF,$FF0F,$FF00,$0F00'
endMask                 dc      i2'$00F0,$00FF,$F0FF,$FFFF'
queueRun                phy
                        sta     zTemp00
                        and     #3
                        asl     a
                        tay
                        lda     startMask,y
                        sta     zTemp02
                        lda     zTemp00
                        and     #$FFFC
                        lsr     a
                        clc
                        adc     zShotRow
                        sta     zTemp03
                        lda     zTemp01
                        dec     a
                        and     #3
                        asl     a
                        tay
                        lda     zTemp01
                        dec     a
                        and     #$FFFC
                        lsr     a
                        clc
                        adc     zShotRow
                        sta     zTemp04
                        ldx     zBeamEnd
qrLoop                  lda     zTemp03
                        sta     beamAddress,x
                        cmp     zTemp04
                        beq     qrLast
                        lda     zTemp02
                        jsr     qrSave
                        lda     #$FFFF
                        sta     zTemp02
                        inc     zTemp03
                        inc     zTemp03
                        bra     qrLoop
qrLast                  lda     zTemp02
                        and     endMask,y
                        jsr     qrSave
                        stx     zBeamEnd
                        ply
                        rts
qrSave                  eor     #$FFFF
                        sta     beamKeep,x
                        eor     #$FFFF
                        and     zShotInk
                        sta     beamInk,x
                        inx
                        inx
                        rts

drawShots               entry
                        ldy     #0
                        cpy     zBeamEnd
                        beq     dwDone
dwNext                  ldx     beamAddress,y
                        lda     SCREEN_ROW_BASE,x
                        and     beamKeep,y
                        ora     beamInk,y
                        sta     SCREEN_ROW_BASE,x
                        iny
                        iny
                        cpy     zBeamEnd
                        bcc     dwNext
                        ldx     #SHOT_END-2
dwSave                  lda     nextAddress,x
                        sta     shotAddress,x
                        lda     nextLength,x
                        sta     shotLength,x
                        dex
                        dex
                        bpl     dwSave
dwDone                  rts

                        END
