                        copy    src/globals.asm

SCORES                  START
                        using   VARIABLES

; Keep DBR in the game bank for both tables and the frozen live score.
; Each row holds low score, high score and three alphabet indices.
ROW_BYTES               gequ     10
TABLE_BYTES             gequ     80
LAST_ROW                gequ     70

; Strictly beat eighth to qualify. Above the cutoff the newest tie
; goes first. Compare the full unsigned score, including $FFFFFFFF.
qualifies               lda     todayScores+2,x
                        cmp     scoreHigh
                        bne     qResult
                        lda     todayScores,x
                        cmp     zScore
qResult                 rts                     ; carry clear if eligible

beginName               entry
                        ldx     #LAST_ROW
                        jsr     qualifies
                        bcs     bnNo
                        lda     #SFX_SCORETABLE
                        jsr     playEffect
                        lda     #1
                        sta     nameLetters
                        stz     nameLetters+2
                        stz     nameLetters+4
                        stz     nameCursor
                        stz     nameBlink
                        stz     nameHeld
                        stz     nameIdle
                        sec
                        rtl
bnNo                    clc
                        rtl

; Space commits only once per physical press. Don't inherit a held
; direction from flight, or let one carry into the next blank cell.
stepName                entry
                        lda     zPressed
                        bit     #IN_FIRE
                        beq     snDirection
                        stz     nameHeld
                        stz     nameIdle
                        inc     nameCursor
                        inc     nameCursor
                        lda     nameCursor
                        cmp     #6
                        bcs     snRecord
                        bra     snAge
snDirection             and     #IN_UP+IN_DOWN
                        bne     snPress
                        lda     nameHeld
                        and     zHeld
                        beq     snRelease
                        dec     nameRepeat
                        bne     snAge
                        bra     snCycle
snRelease               stz     nameHeld
                        bra     snAge
snPress                 lsr     a
                        lda     #IN_UP
                        bcs     snCycle
                        lda     #IN_DOWN
snCycle                 sta     nameHeld
                        lda     #10
                        sta     nameRepeat
                        stz     nameIdle
                        ldx     nameCursor
                        lda     nameHeld
                        cmp     #IN_DOWN
                        beq     snDown
                        inc     nameLetters,x
                        lda     nameLetters,x
                        cmp     #27
                        bcc     snAge
                        stz     nameLetters,x
                        bra     snAge
snDown                  dec     nameLetters,x
                        bpl     snAge
                        lda     #26
                        sta     nameLetters,x
snAge                   inc     nameBlink
                        lda     nameBlink
                        cmp     #60
                        bcc     snIdle
                        stz     nameBlink
snIdle                  inc     nameIdle
                        lda     nameIdle
                        cmp     #600
                        bcs     snRecord
                        clc
                        rtl
snRecord                ldy     #0
                        jsr     insertScore
                        ldx     #TABLE_BYTES+LAST_ROW
                        jsr     qualifies
                        bcs     snDone
                        ldy     #TABLE_BYTES
                        jsr     insertScore
                        lda     #1
                        sta     saveNeeded
snDone                  sec
                        rtl

; Y selects today or all time in the adjacent tables.
insertScore             sty     zTemp00
                        tya
                        clc
                        adc     #LAST_ROW
                        tax
isNext                  cpx     zTemp00
                        beq     isPlace
                        lda     scoreHigh
                        cmp     todayScores-8,x
                        bcc     isPlace
                        bne     isMove
                        lda     zScore
                        cmp     todayScores-10,x
                        bcc     isPlace
isMove                  ldy     #5
isWord                  dex
                        dex
                        lda     todayScores,x
                        sta     todayScores+ROW_BYTES,x
                        dey
                        bne     isWord
                        bra     isNext
isPlace                 lda     zScore
                        sta     todayScores,x
                        lda     scoreHigh
                        sta     todayScores+2,x
                        lda     nameLetters
                        sta     todayScores+4,x
                        lda     nameLetters+2
                        sta     todayScores+6,x
                        lda     nameLetters+4
                        sta     todayScores+8,x
                        rts

scoresOpen              entry
                        ldx     #TABLE_BYTES-2
soSeed                  lda     todayScores,x
                        sta     bestScores,x
                        dex
                        dex
                        bpl     soSeed
                        jml     loadScores
                        END

SCOREFILE               START   PROOF
                        using   VARIABLES
                        copy    src/scorefile.asm
                        END
