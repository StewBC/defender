; World-anchored score effects. Allow a catch and a landing for each
; of the ten humans. Passengers sharing a position share the picture.
AWARD_END               equ     40
AWARD_TICKS             equ     90
AWARD_OFFSET            equ     30
awardEnd                entry
                        ds      2
awardX                  ds      AWARD_END
awardY                  ds      AWARD_END
awardLife               ds      AWARD_END
awardPoints             ds      AWARD_END
awardView               ds      AWARD_END
awardTop                dc      i2'200'
awardBottom             ds      2
awardPainted            ds      2
awardAddress            ds      AWARD_END

; X = human slot before it moves to the hull or resumes walking.
; Score every event even if the same label was already on screen.
showAward               entry
                        pha
                        jsr     addScore
                        ldy     #0
                        sty     zTemp00
                        lda     #AWARD_TICKS+2
                        sta     zTemp01
awFind                  cpy     awardEnd
                        bcs     awNew
                        lda     awardX,y
                        cmp     sprX,x
                        bne     awOther
                        lda     awardY,y
                        cmp     sprY,x
                        beq     awStore
awOther                 lda     awardLife,y
                        cmp     zTemp01
                        bcs     awNext
                        sta     zTemp01
                        sty     zTemp00
awNext                  iny
                        iny
                        bra     awFind
awNew                   cpy     #AWARD_END
                        bcs     awReuse
                        lda     zTemp01
                        beq     awReuse
                        inc     awardEnd
                        inc     awardEnd
                        bra     awStore
awReuse                 ldy     zTemp00
awStore                 pla
                        sta     awardPoints,y
                        lda     #AWARD_TICKS+1
                        sta     awardLife,y
                        lda     sprX,x
                        sta     awardX,y
                        lda     sprY,x
                        sta     awardY,y
                        rts

; Keep the old band and addresses until the next beam chase.
clearAwards             entry
                        stz     awardEnd
                        rts

; Bit 15 of the human mask carries one band spanning all old and
; new labels. Project from the original world position each update.
awardRange              lda     awardTop
                        sta     zTemp06
                        lda     awardBottom
                        sta     zTemp07
                        lda     #SCREENH
                        sta     awardTop
                        stz     awardBottom
                        lda     zTally
                        ora     zGameOver
                        beq     awLive
                        jsr     clearAwards
awLive                  ldx     awardEnd
awLoop                  dex
                        dex
                        bmi     awUnion
                        lda     awardLife,x
                        beq     awTrim
                        dec     awardLife,x
                        bne     awProject
awTrim                  txa
                        inc     a
                        inc     a
                        cmp     awardEnd
                        bne     awLoop
                        stx     awardEnd
                        bra     awLoop
; Put the label clear of the hull as in the demo. Bias by its last
; lit column to test both edges and the world seam in one comparison.
awProject               lda     awardX,x
                        sec
                        sbc     zCamX
                        sec
                        sbc     #AWARD_OFFSET-16
                        bpl     awRight
                        clc
                        adc     #WORLD_W
awRight                 cmp     #SCREENW+16
                        bcs     awHidden
                        sec
                        sbc     #16
                        sta     awardView,x
                        lda     awardY,x
                        cmp     awardTop
                        bcs     awBottom
                        sta     awardTop
awBottom                clc
                        adc     #8
                        cmp     awardBottom
                        bcc     awLoop
                        sta     awardBottom
                        bra     awLoop
awHidden                lda     #SCREENW
                        sta     awardView,x
                        bra     awLoop
awUnion                 lda     awardBottom
                        cmp     zTemp07
                        bcs     awMax
                        lda     zTemp07
awMax                   tay
                        beq     awDone
                        lda     #$8000
                        sta     zTemp03
                        stz     zTemp05
                        ldx     #0
                        lda     awardTop
                        cmp     zTemp06
                        bcc     awBand
                        lda     zTemp06
awBand                  jmp     arInsert
awDone                  rts

; A ten-byte blanker is clamped inside the row, even on a clip.
eraseAwards             ldy     awardPainted
                        beq     awDone
                        stz     awardPainted
eaLoop                  dey
                        dey
                        ldx     awardAddress,y
                        lda     #0
                        jsr     blank8x8
                        inx
                        inx
                        inx
                        inx
                        jsr     blank8x8
                        inx
                        inx
                        inx
                        inx
                        jsr     blank4x8
                        cpy     #0
                        bne     eaLoop
                        rts

drawAwards              ldx     #0
daNext                  cpx     awardEnd
                        bcs     awDone
                        lda     awardLife,x
                        beq     daSkip
                        lda     awardView,x
                        cmp     #SCREENW
                        beq     daSkip
                        phx
                        jsr     drawAward
                        plx
daSkip                  inx
                        inx
                        bra     daNext

; Preserve the signed byte column for the mask. Only the erase
; address is clamped. Clip whole byte columns before touching SHR.
drawAward               lda     awardY,x
                        asl     a
                        tay
                        lda     dt_rows,y
                        sta     zTemp00
                        clc
                        adc     #160
                        sta     zTemp01
                        lda     awardView,x
                        cmp     #$8000
                        ror     a
                        ldy     #0
                        bcc     daEven
                        ldy     #63
daEven                  sty     zTemp02
                        pha
                        cmp     #$8000
                        bcc     daRight
                        lda     #0
daRight                 cmp     #151
                        bcc     daSave
                        lda     #150
daSave                  clc
                        adc     zTemp00
                        ldy     awardPainted
                        sta     awardAddress,y
                        inc     awardPainted
                        inc     awardPainted
                        lda     awardPoints,x
                        cmp     #500
                        beq     daRescue
                        lda     zTemp02
                        clc
                        adc     #award250-award500
                        sta     zTemp02
                        lda     #AWARD_TICKS+(inks250-inks500)/2
                        bra     daInks
daRescue                lda     #AWARD_TICKS
daInks                  sec
                        sbc     awardLife,x
                        and     #$FFFE
                        asl     a
                        tay
                        lda     inks500,y
                        sta     zTemp04
                        lda     inks500+2,y
                        sta     zTemp05
                        ldy     zTemp02
                        pla
                        clc
                        adc     zTemp00
                        tax
                        short   m
                        lda     zTemp04
                        jsr     daDigit
                        lda     zTemp04+1
                        jsr     daDigit
                        lda     zTemp05
                        jsr     daDigit
                        long    m
                        rts

                        longa   off
daDigit                 sta     zGlyphInk
                        lda     #3
                        sta     zTemp03
daColumn                cpx     zTemp00
                        bcc     daAdvance
                        cpx     zTemp01
                        bcs     daAdvance
; background XOR ((background XOR ink) AND glyph mask)
                        lcla    &row
&row                    seta    0
.AWARDROW
                        lda     >SCREEN_ROW_BASE+&row*160,x
                        eor     zGlyphInk
                        and     award500+&row,y
                        eor     >SCREEN_ROW_BASE+&row*160,x
                        sta     >SCREEN_ROW_BASE+&row*160,x
&row                    seta    &row+1
                        aif     &row<7,^AWARDROW
daAdvance               inx
                        iny
                        iny
                        iny
                        iny
                        iny
                        iny
                        iny
                        dec     zTemp03
                        beq     daDone
                        jmp     daColumn
daDone                  rts
                        longa   on
