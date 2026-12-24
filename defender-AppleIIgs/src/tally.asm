; Wave completion. The four rows enter the same sort as the outgoing
; actors. Keep each eight-row footprint for the first frame of flight,
; including the padding touched by blank8x8 on the final erase.
TITLE_Y                 equ     58
COMPLETE_Y              equ     71
BONUS_Y                 equ     108
; Keep all eight rows above the summit at Y 125 for any camera X.
PEOPLE_Y                equ     117

tallyRanges             lda     zTally
                        beq     trOld
                        lda     tallyShown
                        bne     trRows
                        inc     tallyShown
                        jsr     planWaveNumber
                        bra     trRows
trOld                   stz     tallyShown
trRows                  lda     #TITLE_Y
                        ldy     #TITLE_Y+8
                        ldx     #TALLY_TITLE
                        jsr     addRange
                        lda     #COMPLETE_Y
                        ldy     #COMPLETE_Y+8
                        ldx     #TALLY_COMPLETE
                        jsr     addRange
                        lda     #BONUS_Y
                        ldy     #BONUS_Y+8
                        ldx     #TALLY_BONUS
                        jsr     addRange
                        lda     zLastReveal
                        bne     trPeople
                        lda     zTally
                        beq     trDone
                        lda     zRevealed
                        beq     trDone
trPeople                lda     #PEOPLE_Y
                        ldy     #PEOPLE_Y+8
                        ldx     #TALLY_PEOPLE
                        jmp     addRange
trDone                  rts

; Cache the one to five decimal glyph offsets at entry. A heading
; measures 74 + 6*n pixels. Round the left edge to an even pixel.
titleLeft               dc      i2'60,58,57,55,54'
digitColumn             dc      i2'0,28,56,84,112,140,168,196,224,252'
waveDigits              ds      10
waveLength              ds      2
planWaveNumber          stz     waveLength
                        lda     zWave
                        ldy     #0
wnPlace                 ldx     #0
wnCount                 cmp     places,y
                        bcc     wnDigit
                        sbc     places,y
                        inx
                        inx
                        bra     wnCount
wnDigit                 cpx     #0
                        bne     wnKeep
                        ldx     waveLength
                        beq     wnNext
                        ldx     #0
wnKeep                  pha
                        lda     digitColumn,x
                        clc
                        adc     #numberInk-tallyInk
                        ldx     waveLength
                        sta     waveDigits,x
                        inx
                        inx
                        stx     waveLength
                        pla
wnNext                  iny
                        iny
                        cpy     #10
                        bcc     wnPlace
                        rts

; Called within the merged group, before repairing stars or terrain.
; The heading spans at most 104 pixels and the final glyph has padding.
eraseTally              lda     zGroup
                        bit     #TALLY_TITLE
                        beq     etDone
                        ldx     #$2000+TITLE_Y*160+54
                        ldy     #14
                        jsr     eraseRow
etDone                  lda     zGroup
                        bit     #TALLY_COMPLETE
                        beq     etBonus
                        ldx     #$2000+COMPLETE_Y*160+66
                        ldy     #7
                        jsr     eraseRow
etBonus                 lda     zGroup
                        bit     #TALLY_BONUS
                        beq     etPeople
                        ldx     #$2000+BONUS_Y*160+64
                        ldy     #9
                        jsr     eraseRow
etPeople                lda     zGroup
                        bit     #TALLY_PEOPLE
                        beq     etReturn
                        stz     zLastReveal
                        ldx     #$2000+PEOPLE_Y*160+60
                        ldy     #10
eraseRow                lda     #0
erNext                  jsr     blank8x8
                        inx
                        inx
                        inx
                        inx
                        dey
                        bne     erNext
etReturn                rts

; The star pass leaves the middle clear for the cyan OR masks
; and the survivors that stay in place between reveals.
paintTally              lda     zGroup
                        bit     #TALLY_TITLE
                        beq     ptComplete
                        ldx     waveLength
                        lda     titleLeft-2,x
                        clc
                        adc     #TITLE_Y*160
                        tax
                        ldy     #0
                        lda     #19
                        jsr     paintColumns
                        stz     zTemp01
ptDigit                 dex                     ; overlap two padding pixels
                        ldy     zTemp01
                        lda     waveDigits,y
                        tay
                        lda     #2
                        jsr     paintColumns
                        inc     zTemp01
                        inc     zTemp01
                        lda     zTemp01
                        cmp     waveLength
                        bcc     ptDigit
ptComplete              lda     zGroup
                        bit     #TALLY_COMPLETE
                        beq     ptBonus
                        ldx     #COMPLETE_Y*160+66
                        ldy     #completeInk-tallyInk
                        lda     #14
                        jsr     paintColumns
ptBonus                 lda     zGroup
                        bit     #TALLY_BONUS
                        beq     ptPeople
                        ldx     #BONUS_Y*160+64
                        ldy     #bonusInk-tallyInk
                        lda     #17
                        jsr     paintColumns
; Centre the entire survivor run before revealing the first person.
; The previous icons remain in place until the next wave.
ptPeople                lda     zGroup
                        bit     #TALLY_PEOPLE
                        beq     ptDone
ptReveal                lda     zLastReveal
                        cmp     zRevealed
                        bcs     ptDone
                        asl     a
                        asl     a
                        clc
                        adc     #$2000+PEOPLE_Y*160+81
                        sec
                        sbc     zHumans
                        sbc     zHumans
                        tay
                        jsl     HUMAN_000A
                        inc     zLastReveal
                        bra     ptReveal
ptDone                  rts

; X = screen offset, Y = offset into the packed columns, A = count.
paintColumns            sta     zTemp00
pcNext                  lda     tallyInk,y
                        ora     >SCREEN_BASE,x
                        sta     >SCREEN_BASE,x
                        lda     tallyInk+2,y
                        ora     >SCREEN_BASE+160,x
                        sta     >SCREEN_BASE+160,x
                        lda     tallyInk+4,y
                        ora     >SCREEN_BASE+320,x
                        sta     >SCREEN_BASE+320,x
                        lda     tallyInk+6,y
                        ora     >SCREEN_BASE+480,x
                        sta     >SCREEN_BASE+480,x
                        lda     tallyInk+8,y
                        ora     >SCREEN_BASE+640,x
                        sta     >SCREEN_BASE+640,x
                        lda     tallyInk+10,y
                        ora     >SCREEN_BASE+800,x
                        sta     >SCREEN_BASE+800,x
                        lda     tallyInk+12,y
                        ora     >SCREEN_BASE+960,x
                        sta     >SCREEN_BASE+960,x
                        inx
                        inx
                        tya
                        clc
                        adc     #14
                        tay
                        dec     zTemp00
                        bne     pcNext
                        rts
