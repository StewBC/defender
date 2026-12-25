; WCBackground drawMinMap. The scanner shows all eight screens at once.
; Each dot covers 16 world pixels across and 8 down. The white brackets
; stay put while the mountains, ship and other blips move underneath.
;
; In 320 mode the IIgs packs two pixels into each byte. The high four
; bits (the high nibble) give the colour on the left, the low four on
; the right. A 160-pixel map takes 80 bytes per row.
;
; Lay two copies of the world end to end on each row. Start anywhere
; in the first copy and we can read 80 bytes straight through the seam.
; Shift a second set one pixel to the left. Now we can start on an odd
; column too, without having to shift pixels while the game is running.
mapEven                 ds      1280                                           ; Eight rows, each with two 80-byte copies
mapOdd                  ds      1280                                           ; Same ridge shifted one pixel to the left
mapShown                ds      2                                              ; First column on display plus 1, or 0 if blank
mapWave                 ds      2                                              ; Wave number used for the current frame colour
mapColors               dc      i2'$2222,$7777,$5555,$3333,$6666,$4444,$1111'

; Build the miniature ridge once, after terrainInit has filled groundY.
; Sample the same heights the player flies over, starting at world X 0.
buildScanner            entry
                        ldx     #1278                                          ; Start at the last word in the 1280 bytes
msZero                  stz     mapEven,x                                      ; Clear two bytes at a time
                        dex
                        dex                                                    ; Back up to the preceding word
                        bpl     msZero                                         ; Include the word at offset 0
                        stz     zTemp00                                        ; Start at scanner column 0
                        ldx     #WORLD_W-16                                    ; Its neighbour to the left is across the seam
                        jsr     msHeight                                       ; Sample the last column of the world
                        sta     zTemp01                                        ; Keep its row for the first join

; Join successive samples with a vertical line in the new column.
; Row numbers grow down the screen. Draw from top to bottom either way,
; leaving out the old height unless the two samples are level.
; We use each row as an index into dt_rows, so one step is two bytes.
msColumn                lda     zTemp00                                        ; Which scanner column are we drawing?
                        asl     a                                              ; Multiply by 16 to get back to world pixels
                        asl     a
                        asl     a
                        asl     a
                        tax                                                    ; X now picks a height from groundY
                        jsr     msHeight                                       ; Convert it to a row in the miniature ridge
                        sta     zTemp02                                        ; Keep the new height for the next join
                        cmp     zTemp01                                        ; Compare with the column on our left
                        bcs     msDown                                         ; A larger row is downhill, equal is level
                        ldy     zTemp01                                        ; Uphill, so the old point is lower down
                        dey
                        dey                                                    ; Stop one row above that point
                        sty     zTemp03                                        ; Save the last row to paint
                        bra     msPaint                                        ; A still holds the top of the climb
msDown                  sta     zTemp03                                        ; The new point is the bottom of the drop
                        beq     msPaint                                        ; Still equal from CMP? One dot is enough
                        lda     zTemp01                                        ; Start at the previous height
                        inc     a
                        inc     a                                              ; Move one row down before painting

; Paint one dot. The IIgs screen and our doubled map both use 160 bytes
; per row, so the same table can find the start of a row in either one.
msPaint                 tay                                                    ; Y selects the row to paint
                        lda     zTemp00                                        ; Get the column in pixels
                        lsr     a                                              ; Divide by 2, leaving odd or even in carry
                        php                                                    ; Save the flags before the address arithmetic
                        clc
                        adc     dt_rows,y                                      ; Add the start of this row
                        sec
                        sbc     #$2000                                         ; Remove the screen base to get a map offset
                        tax                                                    ; X selects the byte containing our dot
                        plp                                                    ; Recover the odd/even bit in carry
                        lda     #$A0                                           ; Put colour $A in the left pixel
                        bcc     msNibble                                       ; An even column uses that pixel
                        lda     #$0A                                           ; An odd column needs the right pixel instead
msNibble                short   m                                              ; Work on just this byte, leaving X and Y wide
                        ora     mapEven,x                                      ; Keep any dot already in the other half
                        sta     mapEven,x                                      ; Paint the first copy of the world
                        sta     mapEven+80,x                                   ; Repeat 80 bytes farther along the same row
                        long    m                                              ; Use 16-bit A again for address arithmetic
                        iny
                        iny                                                    ; Advance one entry in dt_rows
                        cpy     zTemp03                                        ; Have we passed the bottom of the join?
                        bcc     msRise                                         ; Still above it, paint another dot
                        beq     msRise                                         ; Paint the bottom dot too
                        lda     zTemp02                                        ; The join is complete
                        sta     zTemp01                                        ; This becomes the height on our left
                        inc     zTemp00                                        ; Move one scanner pixel to the right
                        lda     zTemp00
                        cmp     #160                                           ; All 2560 world pixels accounted for?
                        bcc     msColumn                                       ; Keep sampling until we have all 160 columns

; Make the copy for odd starts. Call four pixels A B C D. In memory
; they occupy bytes $AB and $CD. We want B and C together in one byte.
; Even at column 159 we only copy bytes 79..158 from mapOdd. Byte 159
; is padding, so it doesn't matter if it picks up the next row's pixel.
                        ldx     #1278                                          ; Last offset where a two-byte read fits
msShift                 lda     mapEven,x                                      ; Low byte first, so A holds $CDAB
                        xba                                                    ; Exchange the bytes to get $ABCD
                        lsr     a                                              ; Shift right by one pixel
                        lsr     a
                        lsr     a
                        lsr     a                                              ; Now A holds $0ABC
                        short   m                                              ; Store only the low byte
                        sta     mapOdd,x                                       ; $BC starts one pixel later than $AB
                        long    m                                              ; Read a full pair of bytes next time
                        dex                                                    ; Back up one byte so the pairs overlap
                        bpl     msShift                                        ; Continue through the pair at offset 0
                        rts

msRise                  tya                                                    ; Bring the next row back into A
                        bra     msPaint                                        ; Paint it in the same column

; X is a world pixel. Return twice the row number within the ridge.
; The scanner starts at screen row 5. Count down 120 / 8 = 15 rows
; and we reach row 20, where the first row of our ridge will go.
; World Y 120..127 lands on row 20, 128..135 on row 21, and so on.
; Dividing by 8 and doubling for dt_rows would take four shifts.
; Two shifts and a mask give the same even offset.
msHeight                lda     groundY,x                                      ; Read the terrain at this world X
                        and     #255                                           ; Keep just this height from the two bytes read
                        sec
                        sbc     #15*8                                          ; Measure down from world Y 120
                        lsr     a
                        lsr     a                                              ; Divide the distance by 4
                        and     #$FE                                           ; Round down to an even byte offset in dt_rows
                        rts

; Draw the white brackets for a new game or the rescue demo. One screen
; spans 320 / 16 = 20 scanner pixels, centred at screen X 150..169.
; The ends stop short of rows 9..28 so erasing blips leaves them alone.
;
; SCREEN_BASE is $012000. The > asks Orca/M to include the bank in the
; address. With shadowing on, the IIgs copies our writes in bank $01
; to video memory. Allow 160 bytes per screen row and two pixels per byte.
scannerInit             entry
                        stz     mapShown                                       ; Force the first draw of the ridge
                        stz     zBlips                                         ; No old blips to erase
                        lda     #$1111                                         ; Four white pixels in one 16-bit word
                        ldx     #8                                             ; Start at the last word of the ten-byte span
siView                  sta     >SCREEN_BASE+5*160+75,x                        ; Draw the top bracket from right to left
                        sta     >SCREEN_BASE+30*160+75,x                       ; Draw the same four pixels on the bottom one
                        dex
                        dex                                                    ; Back up two bytes, or four pixels
                        bpl     siView                                         ; Offsets 8, 6, 4, 2 and 0 fill the 20 pixels
                        short   m                                              ; Switch A to 8 bits for the ends
                        lda     #$10                                           ; White on the left, black on the right
                        sta     >SCREEN_BASE+6*160+75                          ; Byte 75 starts the left end at X 150
                        sta     >SCREEN_BASE+7*160+75
                        sta     >SCREEN_BASE+29*160+75                         ; Turn the bottom bracket up one row
                        lda     #$01                                           ; Black on the left, white on the right
                        sta     >SCREEN_BASE+6*160+84                          ; Byte 84 covers X 168 and 169
                        sta     >SCREEN_BASE+7*160+84
                        sta     >SCREEN_BASE+29*160+84                         ; Finish the lower right corner at X 169
                        long    m                                              ; Back to 16 bits for the wave number

; Fall through here at startup. On a wave change we can call scanFrame
; directly and leave the white brackets alone.
;
; Seven frame colours repeat. Find the remainder of wave / 7 a bit at
; a time. Bringing down one bit can take a remainder of 6 up to 13,
; so we only ever need to subtract 7 once per bit.
scanFrame               lda     zWave                                          ; Which wave are we on?
                        sta     mapWave                                        ; Remember it so we can spot a change
                        sta     zTemp00                                        ; Shift a copy, keeping zWave intact
                        lda     #0                                             ; Start with a remainder of zero
                        ldx     #16                                            ; Use all 16 bits of the wave number
sfHue                   asl     zTemp00                                        ; Push the next high bit into carry
                        rol     a                                              ; Double the remainder and bring that bit in
                        cmp     #7                                             ; Have we reached seven?
                        bcc     sfNext                                         ; Keep any smaller remainder
                        sbc     #7                                             ; CMP left carry set, ready to subtract
sfNext                  dex
                        bne     sfHue                                          ; Bring down the next bit
                        asl     a                                              ; Two bytes per colour in mapColors
                        tax
                        lda     mapColors,x                                    ; Wave 1 picks $7777, four yellow pixels
                        ldx     #78                                            ; Rightmost word in an 80-byte span
siEdges                 sta     >SCREEN_BASE+4*160+40,x                        ; Centre the top edge over the map
                        sta     >SCREEN_BASE+31*160,x                          ; Row 31 runs under both bomb stacks
                        sta     >SCREEN_BASE+31*160+80,x                       ; Fill the right half as well as the left
                        dex
                        dex                                                    ; Move one word to the left
                        bpl     siEdges                                        ; Finish all three spans together

; The map fills bytes 40..119. Use the two pixels immediately outside
; it for the vertical sides. Leave the other pixel in each byte black.
                        pha                                                    ; Save the full colour word on the stack
                        and     #$000F                                         ; Keep the right pixel of the low byte
                        sta     zTemp00                                        ; Left border at screen X 79
                        pla                                                    ; Get the original colour word back
                        and     #$00F0                                         ; This time keep the left pixel
                        sta     zTemp01                                        ; Right border at screen X 240
                        ldx     #26*160                                        ; Start at row 4 + 26, above the bottom line
siSides                 short   m                                              ; Write one byte on each side
                        lda     zTemp00
                        sta     >SCREEN_BASE+4*160+39,x                        ; Right pixel of byte 39
                        lda     zTemp01
                        sta     >SCREEN_BASE+4*160+120,x                       ; Left pixel of byte 120
                        long    m                                              ; Use the full 16 bits for the row offset
                        txa                                                    ; Do the subtraction in A
                        sec
                        sbc     #160                                           ; Move up one screen row
                        tax
                        bpl     siSides                                        ; Stop after drawing row 4
                        rts

; During play, drawHUD calls us after restoring the bytes hidden by the
; old blips. Move the ridge if necessary before it plots the new ones.
scanBackground          entry
                        lda     zWave
                        cmp     mapWave                                        ; Does the frame belong to this wave?
                        beq     sbCamera                                       ; Yes, leave its colour alone
                        jsr     scanFrame                                      ; Redraw just the coloured border

; The 20-pixel view leaves (160 - 20) / 2 = 70 columns on either side.
; Count back 70 * 16 world pixels from the camera to find the left edge
; of the map. This keeps the view centred even when the ship reverses.
sbCamera                lda     zCamX                                          ; World X at the left edge of the playfield
                        sec                                                    ; Start the subtraction with no borrow
                        sbc     #1120                                          ; Back up the 70 columns left of the brackets
                        bcs     sbOrigin                                       ; Carry set means we stayed inside the world
                        adc     #WORLD_W                                       ; A borrow left carry clear, so add one world
sbOrigin                sta     scanOrigin                                     ; blipXY measures each actor from here
                        lda     zGone                                          ; Has the planet been lost?
                        ora     zTally                                         ; Or are we counting survivors?
                        beq     sbVisible                                      ; Both zero, so keep the ridge in view
                        lda     mapShown                                       ; Otherwise, is there still a ridge to erase?
                        beq     sbDone                                         ; Already blank, spare the screen writes
                        stz     mapShown                                       ; The next visible ridge will need a full copy
                        ldx     #78                                            ; Start with the last word on each row
                        lda     #0                                             ; Four black pixels per store
sbClear                 sta     >SCREEN_BASE+20*160+40,x                       ; Clear the same four columns on all eight rows
                        sta     >SCREEN_BASE+21*160+40,x
                        sta     >SCREEN_BASE+22*160+40,x
                        sta     >SCREEN_BASE+23*160+40,x
                        sta     >SCREEN_BASE+24*160+40,x
                        sta     >SCREEN_BASE+25*160+40,x
                        sta     >SCREEN_BASE+26*160+40,x
                        sta     >SCREEN_BASE+27*160+40,x                       ; Row 27 is the last row the ridge can touch
                        dex
                        dex                                                    ; Move left one word
                        bpl     sbClear                                        ; Repeat through the left edge of the map
sbDone                  rts

; Keep the exact origin for the blips. Round only the ridge to the
; nearest column. For example, origins 0..7 show column 0 on the left,
; 8..23 show column 1, and the last 8 pixels wrap back to column 0.
sbVisible               lda     scanOrigin                                     ; Start from the unrounded world position
                        clc
                        adc     #8                                             ; Add half a column before dividing
                        cmp     #WORLD_W                                       ; Did rounding take us across the seam?
                        bcc     sbShift
                        sbc     #WORLD_W                                       ; Wrap back to the start of the world
sbShift                 lsr     a                                              ; Four shifts divide by 16
                        lsr     a
                        lsr     a
                        lsr     a                                              ; A now holds a column from 0 to 159
                        inc     a                                              ; Use 1..160 so zero can mean no ridge
                        cmp     mapShown                                       ; Is that the column already on display?
                        beq     sbDone                                         ; Yes, the restored background is still good
                        sta     mapShown                                       ; Remember the new starting column
                        dec     a                                              ; Back to counting columns from zero

; Two columns share a byte. For example, columns 6 and 7 both start
; at byte 3. For column 7 use the copy we shifted left at msShift.
                        lsr     a                                              ; Halve the column, leaving bit 0 in carry
                        bcc     sbEven                                         ; Even column, use mapEven directly
                        clc
                        adc     #1280                                          ; Skip over mapEven to the start of mapOdd
sbEven                  tay                                                    ; Y follows the source through the seam
                        ldx     #0                                             ; X counts bytes from the left edge of the map

; Copy four pixels on all eight rows before moving right. The screen
; and the doubled map both take 160 bytes per row. Adding 160 to each
; address takes us down one row without having to change X or Y.
sbCopy                  lda     mapEven,y                                      ; Read four pixels from the first ridge row
                        sta     >SCREEN_BASE+20*160+40,x                       ; Byte 40 starts the map at screen X 80
                        lda     mapEven+160,y                                  ; Same columns, one row lower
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
                        lda     mapEven+1120,y                                 ; Seven rows down from the first one
                        sta     >SCREEN_BASE+27*160+40,x                       ; Finish this strip on screen row 27
                        iny
                        iny                                                    ; Read the next word of the ridge
                        inx
                        inx                                                    ; Move four pixels right on the screen
                        cpx     #80                                            ; Have we copied all 160 pixels across?
                        bcc     sbCopy                                         ; Keep going until all eight rows are full
                        rts
