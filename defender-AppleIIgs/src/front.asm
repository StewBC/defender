; WCMainLoop centres the two red lines one character step above
; and below mid-screen. Keep the exact band list through a turn swap.
overShow                entry
                        phb                                                    ; Save the bank used by the game
                        phk                                                    ; The artwork is in the same bank as this code
                        plb                                                    ; Use that bank for the title band tables
                        ldy     #soloOver-titleBands                           ; Start with the single GAME OVER line
                        lda     >twoPlayer                                     ; Read the match type across banks
                        beq     osDraw                                         ; No player name in a solo game
                        ldy     #oneOver-titleBands                            ; Assume PLAYER ONE over GAME OVER
                        lda     >activePlayer                                  ; The left player has offset zero
                        beq     osDraw                                         ; Keep that layout for player one
                        ldy     #twoOver-titleBands                            ; Use the second name for the right player
osDraw                  sty     zLastOver                                      ; Remember the exact list we put on screen
                        jsr     liveBands                                      ; Wait for each band and paint its words
                        plb                                                    ; Give the caller its data bank back
                        rtl                                                    ; Return to the playfield drawing pass

overErase               entry
                        phb                                                    ; Save the caller's bank
                        phk                                                    ; Select the bank containing the band lists
                        plb
                        ldy     zLastOver                                      ; The active player may have changed by now
                        stz     zLastOver                                      ; Retire this message just once
                        jsr     teBand                                         ; Erase the very same rows and widths
                        plb                                                    ; Restore the game bank
                        rtl

; The game-over refresh has removed every actor. Paint each instruction
; after the beam has passed its rows. Terrain starts well below the cells.
playerName              lda     >activePlayer                                  ; Which player earned a place?
                        beq     pnOne                                          ; Offset zero is player one
                        ldy     #twoName-titleBands                            ; Return the offset of PLAYER TWO in Y
                        rts
pnOne                   ldy     #oneName-titleBands                            ; Use PLAYER ONE even in a solo game
                        rts

nameShow                entry
                        phb                                                    ; Keep the caller's bank on the stack
                        phk                                                    ; Use the local captions and font
                        plb
                        jsr     playerName                                     ; Find the name that belongs above the editor
                        jsr     liveBands                                      ; Draw that line after the beam passes
                        ldy     #nameBands-titleBands                          ; Get the instructions for A, Z and Space
                        jsr     liveBands                                      ; Paint the four fixed lines once
                        bra     nsStart                                        ; Draw the first set of initials as well

; On later updates only the three initials and their underlines change. An
; eight-pixel letter takes four bytes in 320 mode. Start each cell eight
; bytes apart to leave an equal gap between letters.
nameSlots               entry
                        phb                                                    ; Save the caller's data bank
                        phk                                                    ; Use the bank containing the character shapes
                        plb
nsStart                 ldx     #123-HUD_H                                     ; The underline ends on row 122
                        jsl     titleWait                                      ; Wait until the beam is below all three cells
                        ldx     #110*160+70                                    ; First letter starts at screen X 140, Y 110
                        ldy     #0                                             ; Use offsets 0, 2 and 4 into nameLetters
nsCell                  phy                                                    ; Save the letter offset across the drawing call
                        phx                                                    ; Keep the screen address while using X to index
                        tyx                                                    ; Use the letter offset in X for the long load
                        lda     >nameLetters,x                                 ; Get a space or letter number
                        plx                                                    ; Recover the screen address
                        phx                                                    ; Save it again for the underline
                        jsr     whiteGlyph                                     ; Paint the selected letter in white
                        plx                                                    ; Return to the start of this cell
                        ply                                                    ; Recover the corresponding letter offset
                        tya                                                    ; Compare this cell with the active one
                        cmp     >nameCursor
                        bcc     nsOff                                          ; Confirmed letters lose their underline
                        bne     nsOn                                           ; Future cells keep a solid line
                        lda     >nameBlink                                     ; Only the current cell blinks
                        cmp     #30                                            ; Show its line for half a second
                        bcs     nsOff                                          ; Black for the other half
nsOn                    lda     #$1111                                         ; Four white pixels per word
                        bra     nsLine
nsOff                   lda     #0                                             ; Erase with black pixels
nsLine                  sta     >SCREEN_BASE+1760,x                            ; Eleven rows below the top of the letter
                        sta     >SCREEN_BASE+1762,x                            ; Fill the other four pixels of the line
                        sta     >SCREEN_BASE+1920,x                            ; Draw a second row for a thicker line
                        sta     >SCREEN_BASE+1922,x
                        txa                                                    ; Work from the original cell address
                        clc
                        adc     #8                                             ; Move right 16 pixels to the next cell
                        tax
                        iny
                        iny                                                    ; Pick up the next two-byte letter number
                        cpy     #6                                             ; All three initials drawn?
                        bcc     nsCell                                         ; Repeat for each remaining cell
                        plb                                                    ; Restore the caller's bank
                        rtl

; No incoming player writes until the following refresh. The next
; normal star pass repairs the portions covered by opaque text.
nameErase               entry
                        phb                                                    ; Preserve the game bank
                        phk                                                    ; Select the same art bank as nameShow
                        plb
                        jsr     playerName                                     ; Find the player's name again
                        jsr     teBand                                         ; Erase its one band
                        ldy     #nameBands-titleBands                          ; Use the fixed instruction list
                        jsr     teBand                                         ; Clear all the instruction bands
                        ldx     #123-HUD_H                                     ; Keep clear of the moving beam
                        jsl     titleWait                                      ; Wait through the bottom underline
                        ldx     #110*160+70                                    ; Same starting address as nameSlots
                        ldy     #13                                            ; Rows 110 through 122 inclusive
                        lda     #0                                             ; Black out the lettering and the lines
neRow                   sta     >SCREEN_BASE,x                                 ; Clear the first eight-pixel cell
                        sta     >SCREEN_BASE+2,x
                        sta     >SCREEN_BASE+8,x                               ; Second cell, eight bytes farther right
                        sta     >SCREEN_BASE+10,x
                        sta     >SCREEN_BASE+16,x                              ; Third cell, leaving the gaps untouched
                        sta     >SCREEN_BASE+18,x
                        txa                                                    ; Start from the same horizontal position
                        clc
                        adc     #160                                           ; One screen row is 160 bytes
                        tax                                                    ; Use that offset for the next three cells
                        lda     #0                                             ; Reload the black pixels after the addition
                        dey                                                    ; Count one complete row
                        bne     neRow                                          ; Continue through the underline
                        plb                                                    ; Go back to the game data bank
                        rtl

; Render the two tables while the palette is black. The glyph routines
; take a byte destination in X and advance by one eight-pixel cell.
hallPaint               entry
                        phb                                                    ; Keep the caller's data bank
                        phk                                                    ; Use the bank containing the Hall artwork
                        plb
                        ldy     #hallBands-titleBands                          ; Logo, headings and the start prompt
                        jsr     pageBands                                      ; Lay down the fixed artwork first
                        jsl     pageSlice                                      ; Start a new frame for the last scores
                        lda     >lastPlayers                                   ; Has anybody finished a match yet?
                        beq     hpRules                                        ; On first boot skip both last scores
                        cmp     #2                                             ; Were there two players?
                        bne     hpSolo                                         ; A solo score gets the LAST SCORE label
                        jsr     hpRight                                        ; Place player two on the right first
                        ldy     #oneLabel-titleBands                           ; Then label the left panel PLAYER ONE
                        bra     hpLeft
hpSolo                  ldy     #lastLabel-titleBands                          ; Use the single-player caption
hpLeft                  jsr     pageBands                                      ; Paint the selected label
                        ldx     #0                                             ; Use the first saved score
                        lda     #26*160+20                                     ; Centre it at pixel 40 on row 26
                        jsr     hpPrevious                                     ; Print the value beneath the label
hpRules                 lda     #$4444                                         ; Colour 4 in all four pixels
                        ldx     #26                                            ; Last word of a 28-byte line
hpRule                  sta     >SCREEN_BASE+77*160+26,x                       ; Underline the left table heading
                        sta     >SCREEN_BASE+77*160+106,x                      ; Repeat 160 pixels to the right
                        dex
                        dex                                                    ; Back up by four pixels
                        bpl     hpRule                                         ; Draw both lines through their left ends

                        stz     rowIndex                                       ; Start at the first row of today's scores
                        lda     #84*160+12                                     ; Left column begins at X 24, Y 84
                        sta     rowDest                                        ; Save the position of the first rank
                        jsr     hpColumn                                       ; Print all eight places in today's table
                        lda     #84*160+92                                     ; Move 80 bytes right at the same height
                        sta     rowDest
                        jsr     hpColumn                                       ; rowIndex has reached the all-time table
                        plb                                                    ; Restore the original bank
                        rtl

hpRight                 ldy     #twoLabel-titleBands                           ; Put PLAYER TWO on the right
                        jsr     pageBands                                      ; Paint the caption over the score
                        ldx     #2                                             ; Use the second saved score word in each array
                        lda     #26*160+140                                    ; Centre this score at X 280
hpPrevious              sta     numberDest                                     ; Remember the centre for frontNumber
                        lda     >savedScore,x                                  ; Fetch the player's low score word
                        sta     numberLow                                      ; Let the decimal conversion use a copy
                        lda     >savedHigh,x                                   ; Bring over the top 16 bits as well
                        sta     numberHigh
                        lda     #1                                             ; Use half the digit width for positioning
                        sta     centred
                        jmp     frontNumber                                    ; Return directly after drawing the score

rowIndex                ds      2                                              ; Byte offset through the two adjacent tables
rowDest                 ds      2                                              ; Screen offset of the current rank
rankIndex               ds      2                                              ; Font index of its printed digit
hpColumn                lda     #28                                            ; digit 1
                        sta     rankIndex                                      ; Start both tables at rank one
                        stz     centred                                        ; Right-align the numbers in the table
hpRow                   lda     rankIndex                                      ; Ranks 1..8 use glyphs 28..35
                        and     #3                                             ; The low bits are zero at 28 and 32
                        bne     hpReady                                        ; Other ranks fit in the current refresh
                        jsl     pageSlice                                      ; four entries per slice
hpReady                 ldx     rowDest                                        ; X points to the rank at the left of the row
                        lda     rankIndex                                      ; Pick the digit for this place
                        jsr     whiteGlyph                                     ; Print it and step one cell right
                        inx
                        inx
                        inx                                                    ; Leave six pixels before the initials
                        ldy     #3                                             ; Copy three letters from this row
hpLetter                phy                                                    ; Keep the count while drawing a letter
                        phx                                                    ; Save the destination for this letter
                        ldx     rowIndex                                       ; Get the table offset
                        lda     >todayScores+4,x                               ; Letters begin after the two score words
                        plx                                                    ; Recover the position in the text line
                        jsr     colourGlyph                                    ; Use the Hall's coloured ink for initials
                        inc     rowIndex
                        inc     rowIndex                                       ; Move to the next letter word
                        ply                                                    ; Recover the number of letters left
                        dey
                        bne     hpLetter                                       ; Finish all three before drawing the score

; The three letters advanced rowIndex by six bytes. Step back six in the
; address expression to read the start of the same row. Four more bytes of
; index advance will reach the next ten-byte record.
                        ldx     rowIndex                                       ; X is now six bytes past the row start
                        lda     >todayScores-6,x                               ; Read the low half from the original row
                        sta     numberLow
                        lda     >todayScores-4,x                               ; Its high half follows two bytes later
                        sta     numberHigh
                        inx
                        inx
                        inx
                        inx                                                    ; X now reaches the next row of the table
                        stx     rowIndex                                       ; Keep that offset across the number drawing
                        lda     rowDest                                        ; Measure from the start of the rank
                        clc
                        adc     #56                                            ; Right edge is 112 pixels farther across
                        sta     numberDest                                     ; Save the end position for alignment
                        jsr     frontNumber                                    ; Convert and draw the full 32-bit score
                        lda     rowDest                                        ; Go back to the start of this line
                        clc
                        adc     #12*160                                        ; Twelve rows down to the next rank
                        sta     rowDest
                        inc     rankIndex                                      ; Select the next digit in the font
                        lda     rankIndex
                        cmp     #36                                            ; Glyph 35 was the eighth and last rank
                        bcc     hpRow                                          ; Continue while another place remains
                        rts

; Right-align all ten unsigned digits. Previous scores are centred in
; the 78-pixel side panels. A zero score still occupies one cell.
numberLow               ds      2                                              ; Low half of the score still to print
numberHigh              ds      2                                              ; High half of the same value
numberDest              ds      2                                              ; Right edge or centre, then next digit address
centred                 ds      2                                              ; Nonzero for the last scores beside the logo
powers                  dc      i4'1000000000,100000000,10000000,1000000,100000,10000,1000,100,10,1'
digitWidths             dc      i2'30,27,24,21,18,15,12,9,6,3'                 ; Remaining width in bytes for 10..1 digits

; Take off one power of ten at a time. The number of successful
; subtractions gives the digit. Keep the low result in scratch space until
; the high word tells us whether the whole subtraction worked.
frontNumber             stz     zTemp03                                        ; No significant digit seen yet
                        ldy     #0                                             ; Begin with one billion
fnStart                 ldx     #27                                            ; Glyph 27 is the digit zero
fnTry                   lda     numberLow                                      ; Try the remaining score
                        sec
                        sbc     powers,y                                       ; Subtract the low half of this power of ten
                        sta     zTemp00                                        ; Keep the trial result separate for now
                        lda     numberHigh                                     ; Take any borrow into the high half
                        sbc     powers+2,y                                     ; Finish the 32-bit subtraction
                        bcc     fnDigit                                        ; Too large, keep the previous remainder
                        sta     numberHigh                                     ; It fits, keep the new high word
                        lda     zTemp00                                        ; Get the successful low word back
                        sta     numberLow                                      ; Keep it for the next attempt
                        inx                                                    ; Advance one digit in the font
                        bra     fnTry                                          ; How many more times will this power fit?
fnDigit                 lda     zTemp03                                        ; Have we begun printing?
                        bne     fnPrint                                        ; Keep every zero after the first digit
                        cpx     #27                                            ; Is this another leading zero?
                        bne     fnFirst                                        ; A nonzero digit determines the width
                        cpy     #36                                            ; Are we already at the units place?
                        beq     fnFirst                                        ; Print at least one digit for a zero score
                        iny
                        iny
                        iny
                        iny                                                    ; Four bytes per power of ten
                        bra     fnStart                                        ; Skip the leading zero and try the next place
fnFirst                 inc     zTemp03                                        ; Print every remaining digit from here on
                        phx                                                    ; Keep the first glyph while measuring the score
                        tya                                                    ; Y indexes four-byte powers
                        lsr     a                                              ; Halve it to index two-byte widths
                        tax
                        lda     digitWidths,x                                  ; Three bytes per digit still to print
                        ldx     centred                                        ; Do we have a centre or a right edge?
                        beq     fnWidth                                        ; For a right edge subtract the whole width
                        lsr     a                                              ; For a centre subtract just half
fnWidth                 sta     zTemp00                                        ; Keep the distance to the first digit
                        lda     numberDest                                     ; Start at the supplied reference point
                        sec
                        sbc     zTemp00                                        ; Back up by the appropriate number of bytes
                        sta     numberDest                                     ; This is where the first digit belongs
                        plx                                                    ; Recover the glyph number
fnPrint                 phy                                                    ; Preserve the power of ten across the call
                        txa                                                    ; Pass the digit in A
                        ldx     numberDest                                     ; X gives the screen position
                        jsr     whiteGlyph                                     ; This routine advances a whole eight pixels
                        dex                                                    ; Back up two pixels for six-pixel spacing
                        stx     numberDest                                     ; Keep the position for the following digit
                        ply                                                    ; Return to the powers table
                        iny
                        iny
                        iny
                        iny                                                    ; Move to the next four-byte divisor
                        cpy     #40                                            ; Ten places take 40 bytes
                        bcc     fnStart                                        ; Work down through the units
                        rts

; The font stores an eight by eight cell in 32 bytes. Each inked pixel is a
; 3. AND with 1 to turn it white, or with 3 to keep the colour. Row eight
; is padding so we only write seven rows.
whiteGlyph              ldy     #$1111                                         ; Select white in every pixel
                        bra     fgStart
colourGlyph             ldy     #$3333                                         ; Keep the colour of the source lettering
fgStart                 sty     zTemp01                                        ; Save the ink mask for both halves of a row
                        asl     a                                              ; Multiply the glyph number by 32
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        tay                                                    ; Y selects the first word of the character
                        phx                                                    ; Save the starting position for the advance
                        lda     #7                                             ; Seven rows contain the actual shape
                        sta     zTemp02
fgRow                   lda     frontGlyphs,y                                  ; Left four pixels of this row
                        and     zTemp01                                        ; Apply the selected colour
                        sta     >SCREEN_BASE,x                                 ; Write through the shadowed screen bank
                        lda     frontGlyphs+2,y                                ; Fetch the other four pixels
                        and     zTemp01
                        sta     >SCREEN_BASE+2,x                               ; Complete this row of the letter
                        iny
                        iny
                        iny
                        iny                                                    ; Four bytes to the next row of the font
                        txa                                                    ; Now advance the screen address
                        clc
                        adc     #160                                           ; Screen rows are 160 bytes apart
                        tax
                        dec     zTemp02                                        ; Count the row we just drew
                        bne     fgRow                                          ; Repeat through the bottom of the glyph
                        plx                                                    ; Return to the top of the cell
                        inx
                        inx
                        inx
                        inx                                                    ; X now points eight pixels farther right
                        rts
