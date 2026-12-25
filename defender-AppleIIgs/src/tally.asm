; Wave completion. The four rows enter the same sort as the outgoing
; actors. Keep each eight-row footprint for the first frame of flight,
; including the padding touched by blank8x8 on the final erase.
TITLE_Y                 equ     58                                             ; Screen row for ATTACK WAVE and its number
COMPLETE_Y              equ     71                                             ; COMPLETED goes on a separate line
BONUS_Y                 equ     108                                            ; Leave space above BONUS X 100
; Keep all eight rows above the summit at Y 125 for any camera X.
PEOPLE_Y                equ     117                                            ; Survivors occupy rows 117 through 124

tallyRanges             lda     zTally                                         ; Are we still counting the survivors?
                        beq     trOld                                          ; No, schedule the last erase
                        lda     tallyShown                                     ; Was the tally on screen last time?
                        bne     trRows                                         ; Reuse the wave number if it was
                        inc     tallyShown                                     ; Mark the first appearance of these captions
                        jsr     planWaveNumber                                 ; Work out the digits just once
                        bra     trRows                                         ; Include their rows in the beam chase
trOld                   stz     tallyShown                                     ; Retire the tally after this last pass
trRows                  lda     #TITLE_Y                                       ; First row of the heading
                        ldy     #TITLE_Y+8                                     ; Set the end just beyond the eighth row
                        ldx     #TALLY_TITLE                                   ; Give this line its own bit in the group
                        jsr     addRange                                       ; Let it merge with anything crossing these rows
                        lda     #COMPLETE_Y                                    ; Next comes COMPLETED
                        ldy     #COMPLETE_Y+8
                        ldx     #TALLY_COMPLETE                                ; A separate bit lets this line draw on its own
                        jsr     addRange                                       ; Add it to the same sorted list
                        lda     #BONUS_Y                                       ; Start of the bonus line
                        ldy     #BONUS_Y+8
                        ldx     #TALLY_BONUS                                   ; Mark BONUS X 100 for drawing or erasure
                        jsr     addRange
                        lda     zLastReveal                                    ; Were any people painted last time?
                        bne     trPeople                                       ; Even on exit those icons need clearing
                        lda     zTally                                         ; Are we still on the tally page?
                        beq     trDone                                         ; No old icons to retire
                        lda     zRevealed                                      ; Has the first survivor been counted?
                        beq     trDone                                         ; Leave this band out if there are none
trPeople                lda     #PEOPLE_Y                                      ; Reserve the row for all the survivors
                        ldy     #PEOPLE_Y+8                                    ; Stop just above the highest summit
                        ldx     #TALLY_PEOPLE                                  ; Keep this band separate from the bonus text
                        jmp     addRange                                       ; Return through the common range builder
trDone                  rts

; Cache the one to five decimal glyph offsets at entry. A heading
; measures 74 + 6*n pixels. Round the left edge to an even pixel.
titleLeft               dc      i2'60,58,57,55,54'                             ; Starting byte for each possible digit count
digitColumn             dc      i2'0,28,56,84,112,140,168,196,224,252'         ; Two 14-byte columns for each number shape
waveDigits              ds      10                                             ; Room for five offsets, one word per digit
waveLength              ds      2                                              ; Bytes in use, twice the number of digits
planWaveNumber          stz     waveLength                                     ; Start an empty string of digit offsets
                        lda     zWave                                          ; Work with the full 16-bit wave number
                        ldy     #0                                             ; Start with the ten-thousands place
wnPlace                 ldx     #0                                             ; X will count this digit in steps of two
wnCount                 cmp     places,y                                       ; Does the current power of ten fit?
                        bcc     wnDigit                                        ; No, X now selects the digit
                        sbc     places,y                                       ; CMP left carry set for this subtraction
                        inx
                        inx                                                    ; One more unit, two bytes per table entry
                        bra     wnCount                                        ; Count how many times this place fits
wnDigit                 cpx     #0                                             ; Is this digit zero?
                        bne     wnKeep                                         ; Keep any nonzero digit
                        ldx     waveLength                                     ; Have we saved a digit already?
                        beq     wnNext                                         ; Omit zeroes before the first one
                        ldx     #0                                             ; But keep a zero in the middle or at the end
wnKeep                  pha                                                    ; Save the remainder before looking up the glyph
                        lda     digitColumn,x                                  ; Offset of the digit in the number artwork
                        clc
                        adc     #numberInk-tallyInk                            ; Measure it from the start of all tally art
                        ldx     waveLength                                     ; Append to the digits already chosen
                        sta     waveDigits,x                                   ; Store a ready-to-use picture offset
                        inx
                        inx                                                    ; Advance by one word
                        stx     waveLength                                     ; Remember how many bytes to draw
                        pla                                                    ; Recover the remaining part of the wave number
wnNext                  iny
                        iny                                                    ; Move one word along the powers of ten
                        cpy     #10                                            ; Have we used all five places?
                        bcc     wnPlace                                        ; Count the next digit
                        rts

; Called within the merged group, before repairing stars or terrain.
; The heading spans at most 104 pixels and the final glyph has padding.
eraseTally              lda     zGroup                                         ; Which parts of the tally are in this group?
                        bit     #TALLY_TITLE                                   ; Does it include ATTACK WAVE?
                        beq     etDone                                         ; Leave other rows until their own group
                        ldx     #$2000+TITLE_Y*160+54                          ; Start at the widest possible title's left edge
                        ldy     #14                                            ; Fourteen squares cover the title and padding
                        jsr     eraseRow                                       ; Erase the whole width whatever the wave number
etDone                  lda     zGroup
                        bit     #TALLY_COMPLETE                                ; Is COMPLETED in the same group?
                        beq     etBonus
                        ldx     #$2000+COMPLETE_Y*160+66                       ; Start at screen X 132
                        ldy     #7                                             ; Seven eight-pixel blocks span the 56 pixels
                        jsr     eraseRow
etBonus                 lda     zGroup
                        bit     #TALLY_BONUS                                   ; Do we own the bonus line?
                        beq     etPeople
                        ldx     #$2000+BONUS_Y*160+64                          ; Start at screen X 128
                        ldy     #9                                             ; Round the 68-pixel line up to nine blocks
                        jsr     eraseRow
etPeople                lda     zGroup
                        bit     #TALLY_PEOPLE                                  ; Are there survivor icons to retire?
                        beq     etReturn                                       ; Nothing more in these rows
                        stz     zLastReveal                                    ; The next wave starts with none painted
                        ldx     #$2000+PEOPLE_Y*160+60                         ; Clear from X 120, just before the first icon
                        ldy     #10                                            ; Allow one square for each of the ten humans
eraseRow                lda     #0                                             ; Fill with black
erNext                  jsr     blank8x8                                       ; Clear an eight-pixel square
                        inx
                        inx
                        inx
                        inx                                                    ; Four bytes move us eight pixels to the right
                        dey                                                    ; One fewer square to erase
                        bne     erNext                                         ; Continue across this line
etReturn                rts

; The star pass leaves the middle clear for the cyan OR masks
; and the survivors that stay in place between reveals.
paintTally              lda     zGroup                                         ; Which lines did the beam just pass?
                        bit     #TALLY_TITLE                                   ; Is the wave heading among them?
                        beq     ptComplete                                     ; Otherwise check the next caption
                        ldx     waveLength                                     ; Twice the number of digits
                        lda     titleLeft-2,x                                  ; Length 2 selects the first centring offset
                        clc
                        adc     #TITLE_Y*160                                   ; Add the row to the horizontal byte offset
                        tax                                                    ; X indexes the screen from SCREEN_BASE
                        ldy     #0                                             ; The fixed lettering comes first in tallyInk
                        lda     #19                                            ; Nineteen columns of four pixels each
                        jsr     paintColumns                                   ; Draw ATTACK WAVE and leave X after the text
                        stz     zTemp01                                        ; Begin with the leading digit
ptDigit                 dex                                                    ; Back up one byte over two padding pixels
                        ldy     zTemp01                                        ; Which digit comes next?
                        lda     waveDigits,y                                   ; Read its saved position in the artwork
                        tay                                                    ; Y follows the source columns
                        lda     #2                                             ; Two columns give eight pixels including padding
                        jsr     paintColumns                                   ; The next digit starts six pixels farther right
                        inc     zTemp01
                        inc     zTemp01                                        ; Advance one word in the saved digit list
                        lda     zTemp01
                        cmp     waveLength                                     ; Have we drawn the whole number?
                        bcc     ptDigit                                        ; Continue with the next digit
ptComplete              lda     zGroup
                        bit     #TALLY_COMPLETE                                ; Is it time to draw COMPLETED?
                        beq     ptBonus
                        ldx     #COMPLETE_Y*160+66                             ; Position this line independently of the title
                        ldy     #completeInk-tallyInk                          ; Find its columns relative to tallyInk
                        lda     #14                                            ; Fourteen columns make 56 pixels
                        jsr     paintColumns
ptBonus                 lda     zGroup
                        bit     #TALLY_BONUS                                   ; Does the group include BONUS X 100?
                        beq     ptPeople
                        ldx     #BONUS_Y*160+64                                ; Begin at byte 64 on the bonus row
                        ldy     #bonusInk-tallyInk                             ; Select the bonus wording
                        lda     #17                                            ; Seventeen columns make 68 pixels
                        jsr     paintColumns
; Centre the entire survivor run before revealing the first person.
; The previous icons remain in place until the next wave.
ptPeople                lda     zGroup
                        bit     #TALLY_PEOPLE                                  ; Do the survivors share this group?
                        beq     ptDone
ptReveal                lda     zLastReveal                                    ; How many have we painted already?
                        cmp     zRevealed                                      ; Compare with the count paid for by combatStep
                        bcs     ptDone                                         ; Nothing new to reveal
                        asl     a                                              ; Multiply the number already drawn by four
                        asl     a                                              ; Four bytes give eight pixels between people
                        clc
                        adc     #$2000+PEOPLE_Y*160+81                         ; Start from pixel 162 on the survivor row
                        sec
                        sbc     zHumans                                        ; Move left two pixels for each survivor
                        sbc     zHumans                                        ; And another two, half a place per survivor
                        tay                                                    ; The compiled sprite expects its address in Y
                        jsl     HUMAN_000A                                     ; Paint a standing human at this position
                        inc     zLastReveal                                    ; Only count an icon after it has been drawn
                        bra     ptReveal                                       ; Catch up if more than one was added
ptDone                  rts

; X = screen offset, Y = offset into the packed columns, A = count.
; Each column is four pixels wide and seven rows tall. The art puts its
; seven words together, while the screen separates successive rows by 160
; bytes. Zeroes in the art leave the existing pixels alone.
paintColumns            sta     zTemp00                                        ; Remember how many columns remain
pcNext                  lda     tallyInk,y                                     ; Take the top four pixels of this column
                        ora     >SCREEN_BASE,x                                 ; Keep any lettering in the overlapping margin
                        sta     >SCREEN_BASE,x                                 ; Write the combined word
                        lda     tallyInk+2,y                                   ; Next word in the artwork
                        ora     >SCREEN_BASE+160,x                             ; Next scan line on the screen
                        sta     >SCREEN_BASE+160,x
                        lda     tallyInk+4,y                                   ; Third row of the same four-pixel strip
                        ora     >SCREEN_BASE+320,x
                        sta     >SCREEN_BASE+320,x
                        lda     tallyInk+6,y                                   ; Middle row
                        ora     >SCREEN_BASE+480,x
                        sta     >SCREEN_BASE+480,x
                        lda     tallyInk+8,y
                        ora     >SCREEN_BASE+640,x
                        sta     >SCREEN_BASE+640,x
                        lda     tallyInk+10,y                                  ; Row six starts ten bytes into the column
                        ora     >SCREEN_BASE+800,x
                        sta     >SCREEN_BASE+800,x
                        lda     tallyInk+12,y                                  ; Last word of this column
                        ora     >SCREEN_BASE+960,x
                        sta     >SCREEN_BASE+960,x                             ; Finish the seven painted rows
                        inx
                        inx                                                    ; Move one screen word to the right
                        tya                                                    ; Advance the source by a full column
                        clc
                        adc     #14                                            ; Seven words occupy fourteen bytes
                        tay
                        dec     zTemp00                                        ; One fewer column to paint
                        bne     pcNext                                         ; Continue across the caption
                        rts
