; WCBackground drawMinMap. Each world pixel maps to 1/16 of a column
; and 1/8 of a row. Build two alignments from the real interpolated
; ridge at boot. A duplicate copy makes the seam a single row copy.
mapEven                 ds      1280
mapOdd                  ds      1280
mapShown                ds      2
mapWave                 ds      2
mapColors               dc      i2'$2222,$7777,$5555,$3333,$6666,$4444,$1111'

buildScanner            entry
                        ldx     #1278
msZero                  stz     mapEven,x
                        dex
                        dex
                        bpl     msZero
                        stz     zTemp00
                        ldx     #WORLD_W-16
                        jsr     msHeight
                        sta     zTemp01
msColumn                lda     zTemp00
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        tax
                        jsr     msHeight
                        sta     zTemp02
                        cmp     zTemp01
                        bcs     msDown
                        ldy     zTemp01
                        dey
                        dey
                        sty     zTemp03
                        bra     msPaint
msDown                  sta     zTemp03
                        beq     msPaint
                        lda     zTemp01
                        inc     a
                        inc     a
msPaint                 tay
                        lda     zTemp00
                        lsr     a
                        php
                        clc
                        adc     dt_rows,y
                        sec
                        sbc     #$2000
                        tax
                        plp
                        lda     #$A0
                        bcc     msNibble
                        lda     #$0A
msNibble                short   m
                        ora     mapEven,x
                        sta     mapEven,x
                        sta     mapEven+80,x
                        long    m
                        iny
                        iny
                        cpy     zTemp03
                        bcc     msRise
                        beq     msRise
                        lda     zTemp02
                        sta     zTemp01
                        inc     zTemp00
                        lda     zTemp00
                        cmp     #160
                        bcc     msColumn
; Read AB CD as $CDAB and store BC. The last byte is padding.
                        ldx     #1278
msShift                 lda     mapEven,x
                        xba
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        short   m
                        sta     mapOdd,x
                        long    m
                        dex
                        bpl     msShift
                        rts
msRise                  tya
                        bra     msPaint
msHeight                lda     groundY,x
                        and     #255
                        sec
                        sbc     #15*8           ; map row 20 starts at world Y 120
                        lsr     a
                        lsr     a
                        and     #$FE
                        rts

; Rows 9..28 take the blips. Brackets stay outside that band, white
; on every wave. Row 31 clears the bomb stacks.
scannerInit             entry
                        stz     mapShown
                        stz     zBlips
                        lda     #$1111
                        ldx     #8
siView                  sta     >SCREEN_BASE+5*160+75,x
                        sta     >SCREEN_BASE+30*160+75,x
                        dex
                        dex
                        bpl     siView
                        short   m
                        lda     #$10
                        sta     >SCREEN_BASE+6*160+75
                        sta     >SCREEN_BASE+7*160+75
                        sta     >SCREEN_BASE+29*160+75
                        lda     #$01
                        sta     >SCREEN_BASE+6*160+84
                        sta     >SCREEN_BASE+7*160+84
                        sta     >SCREEN_BASE+29*160+84
                        long    m
scanFrame               lda     zWave
                        sta     mapWave
                        sta     zTemp00
                        lda     #0
                        ldx     #16
sfHue                   asl     zTemp00
                        rol     a
                        cmp     #7
                        bcc     sfNext
                        sbc     #7
sfNext                  dex
                        bne     sfHue
                        asl     a
                        tax
                        lda     mapColors,x
                        ldx     #78
siEdges                 sta     >SCREEN_BASE+4*160+40,x
                        sta     >SCREEN_BASE+31*160,x
                        sta     >SCREEN_BASE+31*160+80,x
                        dex
                        dex
                        bpl     siEdges
                        pha
                        and     #$000F
                        sta     zTemp00
                        pla
                        and     #$00F0
                        sta     zTemp01
                        ldx     #26*160
siSides                 short   m
                        lda     zTemp00
                        sta     >SCREEN_BASE+4*160+39,x
                        lda     zTemp01
                        sta     >SCREEN_BASE+4*160+120,x
                        long    m
                        txa
                        sec
                        sbc     #160
                        tax
                        bpl     siSides
                        rts

; Replace the eight terrain rows only on a change of map column.
; The whole camera view occupies X 150..169, even through a reverse.
scanBackground          entry
                        lda     zWave
                        cmp     mapWave
                        beq     sbCamera
                        jsr     scanFrame
sbCamera                lda     zCamX
                        sec
                        sbc     #1120
                        bcs     sbOrigin
                        adc     #WORLD_W
sbOrigin                sta     scanOrigin
                        lda     zGone
                        ora     zTally
                        beq     sbVisible
                        lda     mapShown
                        beq     sbDone
                        stz     mapShown
                        ldx     #78
                        lda     #0
sbClear                 sta     >SCREEN_BASE+20*160+40,x
                        sta     >SCREEN_BASE+21*160+40,x
                        sta     >SCREEN_BASE+22*160+40,x
                        sta     >SCREEN_BASE+23*160+40,x
                        sta     >SCREEN_BASE+24*160+40,x
                        sta     >SCREEN_BASE+25*160+40,x
                        sta     >SCREEN_BASE+26*160+40,x
                        sta     >SCREEN_BASE+27*160+40,x
                        dex
                        dex
                        bpl     sbClear
sbDone                  rts
sbVisible               lda     scanOrigin
                        clc
                        adc     #8
                        cmp     #WORLD_W
                        bcc     sbShift
                        sbc     #WORLD_W
sbShift                 lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        inc     a               ; zero means no terrain
                        cmp     mapShown
                        beq     sbDone
                        sta     mapShown
                        dec     a
                        lsr     a
                        bcc     sbEven
                        clc
                        adc     #1280
sbEven                  tay
                        ldx     #0
sbCopy                  lda     mapEven,y
                        sta     >SCREEN_BASE+20*160+40,x
                        lda     mapEven+160,y
                        sta     >SCREEN_BASE+21*160+40,x
                        lda     mapEven+320,y
                        sta     >SCREEN_BASE+22*160+40,x
                        lda     mapEven+480,y
                        sta     >SCREEN_BASE+23*160+40,x
                        lda     mapEven+640,y
                        sta     >SCREEN_BASE+24*160+40,x
                        lda     mapEven+800,y
                        sta     >SCREEN_BASE+25*160+40,x
                        lda     mapEven+960,y
                        sta     >SCREEN_BASE+26*160+40,x
                        lda     mapEven+1120,y
                        sta     >SCREEN_BASE+27*160+40,x
                        iny
                        iny
                        inx
                        inx
                        cpx     #80
                        bcc     sbCopy
                        rts
