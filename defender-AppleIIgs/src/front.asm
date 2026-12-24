; WCMainLoop centres the two red lines one character step above
; and below mid-screen. Keep the exact band list through a turn swap.
overShow                entry
                        phb
                        phk
                        plb
                        ldy     #soloOver-titleBands
                        lda     >twoPlayer
                        beq     osDraw
                        ldy     #oneOver-titleBands
                        lda     >activePlayer
                        beq     osDraw
                        ldy     #twoOver-titleBands
osDraw                  sty     zLastOver
                        jsr     liveBands
                        plb
                        rtl

overErase               entry
                        phb
                        phk
                        plb
                        ldy     zLastOver
                        stz     zLastOver
                        jsr     teBand
                        plb
                        rtl

; The game-over refresh has removed every actor. Paint each instruction
; after the beam has passed its rows. Terrain starts well below the cells.
playerName              lda     >activePlayer
                        beq     pnOne
                        ldy     #twoName-titleBands
                        rts
pnOne                   ldy     #oneName-titleBands
                        rts

nameShow                entry
                        phb
                        phk
                        plb
                        jsr     playerName
                        jsr     liveBands
                        ldy     #nameBands-titleBands
                        jsr     liveBands
                        bra     nsStart
nameSlots               entry
                        phb
                        phk
                        plb
nsStart                 ldx     #123-HUD_H
                        jsl     titleWait
                        ldx     #110*160+70
                        ldy     #0
nsCell                  phy
                        phx
                        tyx
                        lda     >nameLetters,x
                        plx
                        phx
                        jsr     whiteGlyph
                        plx
                        ply
                        tya
                        cmp     >nameCursor
                        bcc     nsOff
                        bne     nsOn
                        lda     >nameBlink
                        cmp     #30
                        bcs     nsOff
nsOn                    lda     #$1111
                        bra     nsLine
nsOff                   lda     #0
nsLine                  sta     >SCREEN_BASE+1760,x
                        sta     >SCREEN_BASE+1762,x
                        sta     >SCREEN_BASE+1920,x
                        sta     >SCREEN_BASE+1922,x
                        txa
                        clc
                        adc     #8
                        tax
                        iny
                        iny
                        cpy     #6
                        bcc     nsCell
                        plb
                        rtl

; No incoming player writes until the following refresh. The next
; normal star pass repairs the portions covered by opaque text.
nameErase               entry
                        phb
                        phk
                        plb
                        jsr     playerName
                        jsr     teBand
                        ldy     #nameBands-titleBands
                        jsr     teBand
                        ldx     #123-HUD_H
                        jsl     titleWait
                        ldx     #110*160+70
                        ldy     #13
                        lda     #0
neRow                   sta     >SCREEN_BASE,x
                        sta     >SCREEN_BASE+2,x
                        sta     >SCREEN_BASE+8,x
                        sta     >SCREEN_BASE+10,x
                        sta     >SCREEN_BASE+16,x
                        sta     >SCREEN_BASE+18,x
                        txa
                        clc
                        adc     #160
                        tax
                        lda     #0
                        dey
                        bne     neRow
                        plb
                        rtl

; Render the two tables while the palette is black. The glyph routines
; take a byte destination in X and advance by one eight-pixel cell.
hallPaint               entry
                        phb
                        phk
                        plb
                        ldy     #hallBands-titleBands
                        jsr     pageBands
                        jsl     pageSlice
                        lda     >lastPlayers
                        beq     hpRules
                        cmp     #2
                        bne     hpSolo
                        jsr     hpRight
                        ldy     #oneLabel-titleBands
                        bra     hpLeft
hpSolo                  ldy     #lastLabel-titleBands
hpLeft                  jsr     pageBands
                        ldx     #0
                        lda     #26*160+20
                        jsr     hpPrevious
hpRules                 lda     #$4444
                        ldx     #26
hpRule                  sta     >SCREEN_BASE+77*160+26,x
                        sta     >SCREEN_BASE+77*160+106,x
                        dex
                        dex
                        bpl     hpRule

                        stz     rowIndex
                        lda     #84*160+12
                        sta     rowDest
                        jsr     hpColumn
                        lda     #84*160+92
                        sta     rowDest
                        jsr     hpColumn
                        plb
                        rtl

hpRight                 ldy     #twoLabel-titleBands
                        jsr     pageBands
                        ldx     #2
                        lda     #26*160+140
hpPrevious              sta     numberDest
                        lda     >savedScore,x
                        sta     numberLow
                        lda     >savedHigh,x
                        sta     numberHigh
                        lda     #1
                        sta     centred
                        jmp     frontNumber

rowIndex                ds      2
rowDest                 ds      2
rankIndex               ds      2
hpColumn                lda     #28             ; digit 1
                        sta     rankIndex
                        stz     centred
hpRow                   lda     rankIndex
                        and     #3
                        bne     hpReady
                        jsl     pageSlice       ; four entries per slice
hpReady                 ldx     rowDest
                        lda     rankIndex
                        jsr     whiteGlyph
                        inx
                        inx
                        inx
                        ldy     #3
hpLetter                phy
                        phx
                        ldx     rowIndex
                        lda     >todayScores+4,x
                        plx
                        jsr     colourGlyph
                        inc     rowIndex
                        inc     rowIndex
                        ply
                        dey
                        bne     hpLetter
                        ldx     rowIndex
                        lda     >todayScores-6,x
                        sta     numberLow
                        lda     >todayScores-4,x
                        sta     numberHigh
                        inx
                        inx
                        inx
                        inx
                        stx     rowIndex
                        lda     rowDest
                        clc
                        adc     #56
                        sta     numberDest
                        jsr     frontNumber
                        lda     rowDest
                        clc
                        adc     #12*160
                        sta     rowDest
                        inc     rankIndex
                        lda     rankIndex
                        cmp     #36
                        bcc     hpRow
                        rts

; Right-align all ten unsigned digits. Previous scores are centred in
; the 78-pixel side panels. A zero score still occupies one cell.
numberLow               ds      2
numberHigh              ds      2
numberDest              ds      2
centred                 ds      2
powers                  dc      i4'1000000000,100000000,10000000,1000000,100000,10000,1000,100,10,1'
digitWidths             dc      i2'30,27,24,21,18,15,12,9,6,3'
frontNumber             stz     zTemp03
                        ldy     #0
fnStart                 ldx     #27
fnTry                   lda     numberLow
                        sec
                        sbc     powers,y
                        sta     zTemp00
                        lda     numberHigh
                        sbc     powers+2,y
                        bcc     fnDigit
                        sta     numberHigh
                        lda     zTemp00
                        sta     numberLow
                        inx
                        bra     fnTry
fnDigit                 lda     zTemp03
                        bne     fnPrint
                        cpx     #27
                        bne     fnFirst
                        cpy     #36
                        beq     fnFirst
                        iny
                        iny
                        iny
                        iny
                        bra     fnStart
fnFirst                 inc     zTemp03
                        phx
                        tya
                        lsr     a
                        tax
                        lda     digitWidths,x
                        ldx     centred
                        beq     fnWidth
                        lsr     a
fnWidth                 sta     zTemp00
                        lda     numberDest
                        sec
                        sbc     zTemp00
                        sta     numberDest
                        plx
fnPrint                 phy
                        txa
                        ldx     numberDest
                        jsr     whiteGlyph
                        dex
                        stx     numberDest
                        ply
                        iny
                        iny
                        iny
                        iny
                        cpy     #40
                        bcc     fnStart
                        rts

whiteGlyph              ldy     #$1111
                        bra     fgStart
colourGlyph             ldy     #$3333
fgStart                 sty     zTemp01
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        tay
                        phx
                        lda     #7
                        sta     zTemp02
fgRow                   lda     frontGlyphs,y
                        and     zTemp01
                        sta     >SCREEN_BASE,x
                        lda     frontGlyphs+2,y
                        and     zTemp01
                        sta     >SCREEN_BASE+2,x
                        iny
                        iny
                        iny
                        iny
                        txa
                        clc
                        adc     #160
                        tax
                        dec     zTemp02
                        bne     fgRow
                        plx
                        inx
                        inx
                        inx
                        inx
                        rts
