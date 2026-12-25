; World-anchored score effects. Allow a catch and a landing for each
; of the ten humans. Passengers sharing a position share the picture.
AWARD_END               equ     40                                             ; Twenty labels with two bytes per slot
AWARD_TICKS             equ     90                                             ; A second and a half at 60 updates per second
AWARD_OFFSET            equ     30                                             ; Start the digits this far left of the human
awardEnd                entry
                        ds      2                                              ; Byte offset just beyond the last slot in use
awardX                  ds      AWARD_END                                      ; World X where the points were earned
awardY                  ds      AWARD_END                                      ; Hold the height even if the human moves
awardLife               ds      AWARD_END                                      ; Updates remaining, zero frees this slot
awardPoints             ds      AWARD_END                                      ; 250 for a safe fall, 500 for a catch or return
awardView               ds      AWARD_END                                      ; Left edge relative to the moving camera
awardTop                dc      i2'200'                                        ; An empty band starts below the screen
awardBottom             ds      2                                              ; Zero means no visible label
awardPainted            ds      2                                              ; Length in bytes of the previous erase list
awardAddress            ds      AWARD_END                                      ; Safe place to start blanking each old label

; X = human slot before it moves to the hull or resumes walking.
; Score every event even if the same label was already on screen.
; Find an existing label at this spot before making a new one. Along the
; way remember the slot with the shortest life left. That gives us
; somewhere to put a new label even when the list is full.
showAward               entry
                        pha                                                    ; Save the amount for the picture
                        jsr     addScore                                       ; Credit the player straight away
                        ldy     #0                                             ; Look through the labels from the start
                        sty     zTemp00                                        ; Remember a possible slot to reuse
                        lda     #AWARD_TICKS+2                                 ; Start above the longest possible lifetime
                        sta     zTemp01                                        ; Any existing label has less time left
awFind                  cpy     awardEnd                                       ; Have we checked every slot?
                        bcs     awNew                                          ; No matching position so far
                        lda     awardX,y                                       ; Take this label's world X
                        cmp     sprX,x                                         ; Same column as the human?
                        bne     awOther                                        ; Different column, keep looking
                        lda     awardY,y                                       ; Check the height as well
                        cmp     sprY,x
                        beq     awStore                                        ; Same spot, restart that label
awOther                 lda     awardLife,y                                    ; How much longer will this one show?
                        cmp     zTemp01                                        ; Compare with the shortest life seen so far
                        bcs     awNext                                         ; Keep the earlier choice on a tie
                        sta     zTemp01                                        ; Remember the shorter life
                        sty     zTemp00                                        ; And where we found it
awNext                  iny
                        iny                                                    ; Advance one slot in all the tables
                        bra     awFind
awNew                   cpy     #AWARD_END                                     ; Is the list already at capacity?
                        bcs     awReuse                                        ; Replace the one closest to expiry
                        lda     zTemp01                                        ; Did we find a zero lifetime?
                        beq     awReuse                                        ; Fill that hole before growing the list
                        inc     awardEnd
                        inc     awardEnd                                       ; Reserve one more word in each table
                        bra     awStore                                        ; Y already points to the new slot
awReuse                 ldy     zTemp00                                        ; Recover the best slot we saw
awStore                 pla                                                    ; Get the points back from the stack
                        sta     awardPoints,y                                  ; Select the number to display
                        lda     #AWARD_TICKS+1                                 ; Allow for the first decrement in awardRange
                        sta     awardLife,y                                    ; Give even a reused label its full lifetime
                        lda     sprX,x                                         ; Take a snapshot of the human's world position
                        sta     awardX,y
                        lda     sprY,x
                        sta     awardY,y                                       ; The label stays here as the camera moves
                        rts

; Keep the old band and addresses until the next beam chase.
clearAwards             entry
                        stz     awardEnd                                       ; Stop updating the labels, leave erasure pending
                        rts

; Bit 15 of the human mask carries one band spanning all old and
; new labels. Project from the original world position each update.
awardRange              lda     awardTop                                       ; Keep the first row of the old drawing
                        sta     zTemp06
                        lda     awardBottom                                    ; And the first row below it
                        sta     zTemp07
                        lda     #SCREENH                                       ; Start the new search below all possible labels
                        sta     awardTop
                        stz     awardBottom                                    ; No visible bottom yet
                        lda     zTally                                         ; Are the survivor bonuses being paid?
                        ora     zGameOver                                      ; Or are we showing GAME OVER?
                        beq     awLive                                         ; Keep the labels during ordinary play
                        jsr     clearAwards                                    ; Otherwise let their old pictures retire
awLive                  ldx     awardEnd                                       ; Start just past the last slot
awLoop                  dex
                        dex                                                    ; Work backwards so we can shorten the list
                        bmi     awUnion                                        ; All slots visited, combine old and new bounds
                        lda     awardLife,x                                    ; Is this slot already free?
                        beq     awTrim
                        dec     awardLife,x                                    ; Age once per update, even out of view
                        bne     awProject                                      ; Still alive, find it on screen
awTrim                  txa                                                    ; Did this expired label sit at the very end?
                        inc     a
                        inc     a                                              ; Add two to get the offset past this slot
                        cmp     awardEnd                                       ; Compare with the current list length
                        bne     awLoop                                         ; Leave a hole if later slots are still in use
                        stx     awardEnd                                       ; Otherwise drop this last slot
                        bra     awLoop                                         ; Check for another empty one before it
; Put the label clear of the hull as in the demo. Bias by its last
; lit column to test both edges and the world seam in one comparison.
awProject               lda     awardX,x                                       ; Return to the original award location
                        sec
                        sbc     zCamX                                          ; Convert world X to the current view
                        sec
                        sbc     #AWARD_OFFSET-16                               ; Move left 30, then right 16 to the last pixel
                        bpl     awRight                                        ; Already on this side of the world seam?
                        clc
                        adc     #WORLD_W                                       ; Wrap a negative distance into the world
awRight                 cmp     #SCREENW+16                                    ; Last pixel can lie up to 16 beyond the screen
                        bcs     awHidden                                       ; The entire label is out of sight
                        sec
                        sbc     #16                                            ; Recover the left edge, possibly negative
                        sta     awardView,x                                    ; Keep this signed position for clipping
                        lda     awardY,x                                       ; Labels stay at their original height
                        cmp     awardTop                                       ; Does this one start higher than the others?
                        bcs     awBottom
                        sta     awardTop                                       ; Extend the band upwards
awBottom                clc
                        adc     #8                                             ; Allow eight rows for the eventual erase
                        cmp     awardBottom                                    ; Does it also reach farther down?
                        bcc     awLoop                                         ; The existing bottom already covers it
                        sta     awardBottom                                    ; Keep the first row below the lowest label
                        bra     awLoop
awHidden                lda     #SCREENW                                       ; X 320 marks a hidden label
                        sta     awardView,x                                    ; Leave it alive so it can scroll back into view
                        bra     awLoop
awUnion                 lda     awardBottom                                    ; How far down do the new pictures reach?
                        cmp     zTemp07                                        ; Compare with the pictures waiting for erasure
                        bcs     awMax
                        lda     zTemp07                                        ; The old bottom is farther down
awMax                   tay                                                    ; Y takes the lower of the two bottom edges
                        beq     awDone                                         ; No labels to draw or erase
                        lda     #$8000                                         ; Use the spare high bit in the human mask
                        sta     zTemp03                                        ; arInsert reads the human bits here
                        stz     zTemp05                                        ; No lander bits for this range
                        ldx     #0                                             ; No general bits either
                        lda     awardTop                                       ; Where does the new drawing start?
                        cmp     zTemp06                                        ; Was the old top higher?
                        bcc     awBand
                        lda     zTemp06                                        ; Include those earlier rows too
awBand                  jmp     arInsert                                       ; Merge this range with the other objects
awDone                  rts

; A ten-byte blanker is clamped inside the row, even on a clip.
eraseAwards             ldy     awardPainted                                   ; How many old addresses do we have?
                        beq     awDone                                         ; Nothing to remove
                        stz     awardPainted                                   ; Consume this list before saving fresh addresses
eaLoop                  dey
                        dey                                                    ; Back up to the last word in the list
                        ldx     awardAddress,y                                 ; Use the address saved at paint time
                        lda     #0                                             ; Black for all three calls
                        jsr     blank8x8                                       ; Erase the first eight pixels
                        inx
                        inx
                        inx
                        inx                                                    ; Move four screen bytes to the right
                        jsr     blank8x8                                       ; Erase the next eight
                        inx
                        inx
                        inx
                        inx                                                    ; Another four bytes across
                        jsr     blank4x8                                       ; Four more pixels complete the ten-byte strip
                        cpy     #0                                             ; Have we used the first entry?
                        bne     eaLoop                                         ; Move back through the saved addresses
                        rts

drawAwards              ldx     #0                                             ; Begin with the first label
daNext                  cpx     awardEnd                                       ; Reached the end of the allocated slots?
                        bcs     awDone
                        lda     awardLife,x                                    ; Is the label still alive?
                        beq     daSkip                                         ; Skip expired slots
                        lda     awardView,x                                    ; Where did awardRange put the left edge?
                        cmp     #SCREENW
                        beq     daSkip                                         ; Skip the marker for a hidden label
                        phx                                                    ; Keep the slot number across the draw
                        jsr     drawAward                                      ; Paint all three digits
                        plx                                                    ; Restore our place
daSkip                  inx
                        inx                                                    ; Advance one word in each table
                        bra     daNext

; Preserve the signed byte column for the mask. Only the erase
; address is clamped. Clip whole byte columns before touching SHR.
drawAward               lda     awardY,x                                       ; First row of the number
                        asl     a                                              ; Double it for the row table
                        tay
                        lda     dt_rows,y                                      ; Get the screen address at the far left
                        sta     zTemp00                                        ; This row's first byte is our lower limit
                        clc
                        adc     #160                                           ; Each screen row is 160 bytes wide
                        sta     zTemp01                                        ; The next row sets the exclusive upper limit
                        lda     awardView,x                                    ; Recover the signed X in pixels
                        cmp     #$8000                                         ; Copy the sign bit into carry
                        ror     a                                              ; Divide by two, leaving odd or even in carry
                        ldy     #0                                             ; Start with the even version of the number
                        bcc     daEven                                         ; Keep that copy for an even pixel
                        ldy     #63                                            ; Skip 9 columns of 7 bytes for the shifted copy
daEven                  sty     zTemp02                                        ; Hold the alignment while we plan the erase
                        pha                                                    ; Save the actual byte position for painting
                        cmp     #$8000                                         ; Was it left of the screen?
                        bcc     daRight
                        lda     #0                                             ; Clamp the erase at the first byte
daRight                 cmp     #151                                           ; Will all ten erase bytes fit on the right?
                        bcc     daSave                                         ; Bytes 0..150 are safe starts
                        lda     #150                                           ; Use the last ten bytes of this row
daSave                  clc
                        adc     zTemp00                                        ; Add the screen row to the safe starting byte
                        ldy     awardPainted                                   ; Where does the next erase entry go?
                        sta     awardAddress,y                                 ; Save the clamped address for next time
                        inc     awardPainted
                        inc     awardPainted                                   ; Leave two bytes for that address
                        lda     awardPoints,x                                  ; Which value did the player earn?
                        cmp     #500
                        beq     daRescue                                       ; The catch and return use the 500 artwork
                        lda     zTemp02                                        ; For a short fall keep the same alignment
                        clc
                        adc     #award250-award500                             ; Move to the 250 masks in the same table
                        sta     zTemp02                                        ; Keep the offset relative to award500
                        lda     #AWARD_TICKS+(inks250-inks500)/2               ; Allow for the later doubling of the ink offset
                        bra     daInks
daRescue                lda     #AWARD_TICKS                                   ; The 500 colours start at offset zero
daInks                  sec
                        sbc     awardLife,x                                    ; Subtract time left to get the animation age
                        and     #$FFFE                                         ; A colour pose lasts two updates
                        asl     a                                              ; Four bytes of ink per pose
                        tay
                        lda     inks500,y                                      ; Read the first two digit colours together
                        sta     zTemp04                                        ; Each byte holds ink for a pair of pixels
                        lda     inks500+2,y                                    ; Third colour followed by a padding byte
                        sta     zTemp05
                        ldy     zTemp02                                        ; Y indexes the selected digit masks
                        pla                                                    ; Recover the true start, even if offscreen
                        clc
                        adc     zTemp00                                        ; Add it to the left edge of this scan line
                        tax                                                    ; X now follows the drawing across the screen
                        short   m                                              ; Paint one byte column at a time
                        lda     zTemp04                                        ; Take the first digit's colour
                        jsr     daDigit                                        ; Draw it and advance X and Y
                        lda     zTemp04+1                                      ; Second ink is the high byte of that word
                        jsr     daDigit
                        lda     zTemp05                                        ; Third ink starts the next word
                        jsr     daDigit
                        long    m                                              ; Return with a 16-bit accumulator
                        rts

; daDigit is called with A already eight bits wide. Tell Orca/M how to
; assemble the immediate operands below. One call paints three byte
; columns, or six pixels, and leaves both indices ready for the next
; digit.
                        longa   off
daDigit                 sta     zGlyphInk                                      ; Keep the ink across the whole digit
                        lda     #3                                             ; Three pairs of pixels across
                        sta     zTemp03
daColumn                cpx     zTemp00                                        ; Does this column start before the screen row?
                        bcc     daAdvance                                      ; Skip it, keeping the mask in step
                        cpx     zTemp01                                        ; Have we crossed the right edge?
                        bcs     daAdvance                                      ; Leave the following screen row untouched
; background XOR ((background XOR ink) AND glyph mask)
                        lcla    &row                                           ; Use an assembly-time counter for the seven rows
&row                    seta    0
.AWARDROW
                        lda     >SCREEN_ROW_BASE+&row*160,x                    ; Read the two pixels under this part of the digit
                        eor     zGlyphInk                                      ; Find the bits that differ from our ink
                        and     award500+&row,y                                ; Keep only changes inside the digit
                        eor     >SCREEN_ROW_BASE+&row*160,x                    ; Apply them to the original pair
                        sta     >SCREEN_ROW_BASE+&row*160,x                    ; Store the new pair in the screen bank
&row                    seta    &row+1                                         ; Advance to the next row at assembly time
                        aif     &row<7,^AWARDROW                               ; Emit seven copies without a runtime loop
daAdvance               inx                                                    ; Move one screen byte right
                        iny
                        iny
                        iny
                        iny
                        iny
                        iny
                        iny                                                    ; Skip the seven mask bytes we just used
                        dec     zTemp03                                        ; How many columns remain in this digit?
                        beq     daDone                                         ; All three pairs of pixels are done
                        jmp     daColumn                                       ; Clip the next column separately
daDone                  rts
                        longa   on                                             ; Assemble subsequent code for a 16-bit A
