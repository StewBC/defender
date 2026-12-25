                        copy    src/globals.asm                                ; Shared limits and direct page fields
                        mcopy   src/macros.asm                                 ; Select byte or word operations as we draw

; Keep the complete effect in the sprite bank. Only direct-page bounds
; and counts cross the bank boundary during the chase.
SPARKS                  START   GAME                                           ; Put the spark tables beside the sprite code
                        using   GAMEDATA                                       ; dt_rows gives us a screen address for each row
sparkSeed               dc      i2'1'                                          ; A nonzero seed starts the random sequence
sparkX                  ds      SPARK_END                                      ; One word per spark, in 128ths of a pixel
sparkY                  ds      SPARK_END                                      ; Vertical position in the same units
sparkDX                 ds      SPARK_END                                      ; Signed distance to step right each update
sparkDY                 ds      SPARK_END                                      ; Positive values travel down the screen
queuedDX                ds      SPARK_END                                      ; Ready for the next hit, even as this one fades
queuedDY                ds      SPARK_END                                      ; Give each spark its own vertical kick too

; Alternate lists so the chase never has to copy the erase records.
; Each half of sparkAddr has room for 96 words. While one half lists the
; dots still on screen, build the next picture in the other half. Swapping
; the two only takes a change of 192 in the starting offset.
sparkPage               ds      2                                              ; Byte offset of the list we last painted
sparkAddr               ds      SPARK_END*2                                    ; Two lists of offsets from SCREEN_BASE

; One private xorshift16 stream (7,9,8). Use seven bits per axis
; like WCExplosionFX. The original Y offset points up the screen.
; Mix the seed with three shifted copies of itself. XBA exchanges the two
; bytes in A, so a shift by eight costs just one instruction. Keep X free to
; select the particle we are preparing.
sparkRoll               lda     sparkSeed                                      ; Start with all 16 bits of the previous draw
                        xba                                                    ; Move the low byte up eight places
                        lsr     a                                              ; Shift back one, saving the displaced bit
                        bcc     srLow                                          ; Was the low bit of the original high byte set?
                        ora     #$8000                                         ; If so, it belongs at the top of the result
srLow                   and     #$FF80                                         ; Clear the bottom seven bits to finish seed << 7
                        eor     sparkSeed                                      ; Mix it into the original with exclusive OR
                        sta     sparkSeed                                      ; Keep this intermediate value for the next mix
                        xba                                                    ; Bring the high byte down
                        and     #255                                           ; Discard the original low byte
                        lsr     a                                              ; One more shift makes nine places to the right
                        eor     sparkSeed                                      ; Mix that back into the current seed
                        sta     sparkSeed
                        xba                                                    ; Move the low byte to the top again
                        and     #$FF00                                         ; Leave zeroes in the bottom eight bits
                        eor     sparkSeed                                      ; Finish with a shift left by eight
                        sta     sparkSeed                                      ; Save the seed for the next call
                        xba                                                    ; Take the random value from the high byte
                        and     #$FE                                           ; Seven bits plus a zero for word alignment
                        tay                                                    ; Pick one of 128 entries
                        lda     sparkJitter,y                                  ; Return the extra speed in 128ths of a pixel
                        rts

; Prepare the first burst before flight. Later deaths refill this
; queue over 48 updates, keeping 192 random draws off the hit frame.
primeSparks             entry
                        phb                                                    ; Keep the caller's bank on the stack
                        phk                                                    ; Push the bank containing these routines
                        plb                                                    ; Use that bank for the local arrays
                        ldx     #SPARK_END-2                                   ; Last of the 96 velocity pairs
prPair                  jsr     queueSpark                                     ; Prepare both components of one spark
                        dex
                        dex                                                    ; Back up one word in all four arrays
                        bpl     prPair                                         ; Include the pair at offset zero
                        plb                                                    ; Return to the game data bank
                        rtl                                                    ; Match the long call from gameRun

; The template sends four sparks at different speeds in each of 24
; directions. A small independent change on each axis breaks up the straight
; spokes.
queueSpark              jsr     sparkRoll                                      ; Draw a horizontal variation
                        clc
                        adc     sparkBaseX,x                                   ; Add it to the template's X speed
                        sta     queuedDX,x                                     ; Save the speed until the next ship is hit
                        jsr     sparkRoll                                      ; Draw again so the axes vary independently
                        sta     zTemp02                                        ; Keep the Y adjustment while we get the base
                        lda     sparkBaseY,x                                   ; Start with the template's vertical speed
                        sec
                        sbc     zTemp02                                        ; Subtract because screen rows increase downwards
                        sta     queuedDY,x                                     ; Save this spark's second component
; First pose stays entirely inside the hull. Cache its relative row
; while preparing the velocity, before the hit needs the DOC too.
                        clc
                        adc     #320                                           ; Add two rows plus half a pixel for rounding
                        asl     a                                              ; Two shifts and XBA put the row in bits 1..7
                        asl     a
                        xba                                                    ; Bring those bits into the low byte
                        and     #$FE                                           ; Drop the fraction and leave a word offset
                        tay
                        lda     firstRows,y                                    ; Get the distance in bytes from the hull's top
                        sta     firstRow,x                                     ; Save the lookup for the busy first update
                        rts
firstRows               dc      i2'0,160,320,480,640'                          ; A top row of 0..4 leaves room for both rows
firstRow                ds      SPARK_END                                      ; One precomputed row offset per particle

; Centre the 2x2 spark on the 15x6 hull. The half-pixel biases round
; X to the nearest byte and Y to the nearest row at paint time.
startSparks             entry
                        phb                                                    ; Save the game's data bank
                        phk
                        plb                                                    ; Address the local spark tables
                        lda     zShipX                                         ; Hull's left edge in screen pixels
                        clc
                        adc     #7                                             ; Move seven pixels in to the centre
                        jsr     sparkScale                                     ; Scale by 128 and add the rounding bias
                        sta     zTemp00                                        ; Common X origin for the entire burst
                        lda     zShipY                                         ; Do the same from the top of the hull
                        clc
                        adc     #2                                             ; Centre two spark rows inside six hull rows
                        jsr     sparkScale
                        sta     zTemp01                                        ; Keep the starting Y in 128ths of a pixel
                        lda     zShipY                                         ; For drawing we also need the top row's address
                        asl     a                                              ; Use two bytes per dt_rows entry
                        tax
                        lda     >dt_rows,x                                     ; Read across banks with a long address
                        sec
                        sbc     #$2000                                         ; Make the offset relative to SCREEN_BASE
                        sta     zTemp02                                        ; All first-row offsets start from here
; Prepare the first positions and paint list together. The hull
; bounds from prepareShots already contain rows 0..4 plus one.
                        lda     sparkPage                                      ; Which half was last on screen?
                        eor     #SPARK_END                                     ; Toggle between offsets 0 and 192
                        tay                                                    ; Y fills the free half of the address list
                        ldx     #0                                             ; X walks the 96 particles
ssNext                  lda     queuedDX,x                                     ; Take the horizontal speed prepared earlier
                        sta     sparkDX,x                                      ; Keep it for all later updates
                        clc
                        adc     zTemp00                                        ; Advance once from the common starting X
                        sta     sparkX,x                                       ; Keep the fractional part for smooth travel
                        xba                                                    ; A pair of pixels is 256 units wide
                        and     #255                                           ; The high byte gives the screen byte column
                        clc
                        adc     firstRow,x                                     ; Add the row offset prepared with this velocity
                        adc     zTemp02                                        ; Then the hull's top row in screen bytes
                        sta     sparkAddr,y                                    ; Queue the first dot without touching the screen
                        lda     queuedDY,x                                     ; Fetch the matching vertical speed
                        sta     sparkDY,x                                      ; Use it again on each later update
                        clc
                        adc     zTemp01                                        ; Advance one step down or up from the centre
                        sta     sparkY,x                                       ; Remember the full position for next time
                        iny
                        iny                                                    ; Another two bytes in the drawing list
                        inx
                        inx                                                    ; Next particle in the movement tables
                        cpx     #SPARK_END
                        bcc     ssNext                                         ; All 96 fit inside the original hull
                        stx     zSparkNext                                     ; X is now the byte length of the full list
                        lda     #$11                                           ; Two white pixels in one screen byte
                        sta     zSparkInk                                      ; Start the whole burst in white
                        plb                                                    ; Hand the data bank back to the caller
                        rtl

; Keep seven fractional bits. For example, row 2 becomes 256 and the added
; 64 moves us to 2.5. That half pixel lets us round by dropping the fraction
; when we finally choose a screen address.
sparkScale              asl     a                                              ; Multiply the integer coordinate by 128
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        ora     #64                                            ; Bit 6 is free after the seven shifts
                        rts

; All 96 particles advance before sorting. Only the visible rows join
; the ship interval. prepareShots already kept its previous bounds.
planSparks              entry
                        phb                                                    ; Save the caller's bank
                        phk
                        plb                                                    ; Use the arrays beside this code
                        lda     zDeath                                         ; How many updates of this burst remain?
                        cmp     #SPARK_END/4+1                                 ; Two new pairs per update need 48 updates
                        bcs     psBegin                                        ; Leave the queue alone until then
                        asl     a
                        asl     a                                              ; Multiply the countdown by four bytes per pair
                        tax
                        dex
                        dex                                                    ; Step back to the higher of the two slots
                        jsr     queueSpark                                     ; Prepare that spark for the next ship death
                        dex
                        dex                                                    ; Move to its neighbour
                        jsr     queueSpark                                     ; At countdown 1 this fills the very first slot
psBegin                 lda     sparkPage                                      ; Leave the current erase list where it is
                        eor     #SPARK_END                                     ; Select the other half for the new positions
                        sta     zSparkNext                                     ; Use this as a moving write index
                        sta     zTemp02                                        ; Remember the start to get a byte count later
                        lda     #$11                                           ; Start with white for both pixels
                        ldx     zDeath                                         ; Colour depends on the remaining lifetime
                        cpx     #47
                        bcs     psInk                                          ; Stay white through countdown 47
                        lda     #$77                                           ; Yellow for the next 16 updates
                        cpx     #31
                        bcs     psInk                                          ; Keep yellow through countdown 31
                        lda     #$88                                           ; Turn orange for the rest of the burst
psInk                   sta     zSparkInk                                      ; All the visible sparks use this colour

; The converter put the last sparks to disappear first in the list. Fade the
; explosion by shortening the loop every two updates. We never have to move
; a survivor into a gap.
                        lda     zDeath                                         ; Count back towards the last picture
                        dec     a                                              ; Turn countdowns 1 and 2 into the same pair
                        and     #$FFFE                                         ; Use one word index per pair of updates
                        cmp     #12
                        bcc     psFade                                         ; Only the last twelve updates thin the burst
                        lda     #12                                            ; Before then select the full list
psFade                  tax                                                    ; X is an offset into the fade table
                        lda     sparkLimit,x                                   ; Read the byte count of particles still alive
                        sta     zTemp00                                        ; This is the stopping point for the motion loop
                        ldx     #0                                             ; Start with the longest lived spark
psLoop                  lda     sparkX,x                                       ; Take the previous X including its fraction
                        clc
                        adc     sparkDX,x                                      ; Move by this particle's horizontal speed
                        sta     sparkX,x                                       ; Keep all seven fractional bits
                        lda     sparkY,x                                       ; Now advance the vertical coordinate
                        clc
                        adc     sparkDY,x                                      ; Negative speed takes the spark up the screen
                        sta     sparkY,x                                       ; Save it even if no part is visible

; A spark covers two rows. A top at 31 leaves row 32 visible below the HUD.
; A top at 199 leaves just the last row of the screen. Check in fractional
; units before we throw away any high bits.
                        cmp     #PLAY_TOP*128-128                              ; Row 31 is the first possible partial spark
                        bcc     psNext                                         ; Both rows would be inside the HUD
                        cmp     #SCREENH*128
                        bcs     psNext                                         ; Reject rows past 199 and wrapped negative Y
                        ldy     sparkX,x                                       ; Keep X in Y while converting the row
                        cpy     #SCREENW*128
                        bcs     psNext                                         ; Reject left and right misses together
                        asl     a                                              ; Shift the whole row into the high byte
                        xba                                                    ; Get the whole row into the low byte
                        and     #255                                           ; Discard the fractional bits for drawing only
                        cmp     #PLAY_TOP
                        bcc     psAbove                                        ; Top is in the HUD, show the lower row only
                        cmp     #SCREENH-1
                        bcs     psBelow                                        ; Top is at 199, show the upper row only
                        cmp     zCeiling                                       ; Does this spark extend the group upwards?
                        bcs     psBottom
                        sta     zCeiling                                       ; Include the new highest visible row
psBottom                inc     a                                              ; Step past both rows of the spark
                        inc     a
                        cmp     zFloor                                         ; Does the beam need to go farther down?
                        bcc     psRow
                        sta     zFloor                                         ; Extend the bottom of the group
psRow                   dec     a                                              ; Get back to the actual top row
                        dec     a
                        asl     a                                              ; Each entry in dt_rows is a word
                        phx                                                    ; Save the particle number while indexing rows
                        tax
                        lda     >dt_rows,x                                     ; Fetch this row's address in bank $01
                        sec
                        sbc     #$2000                                         ; Measure from the first display byte
                        bra     psAddress                                      ; Join the clipped paths with a normal offset

; Flag single-row clips with bit 15 of the screen-relative offset.
; The screen takes 32000 bytes, so no real offset ever needs $8000. Set that
; bit to tell both the painter and eraser to touch only one row.
psAbove                 lda     #PLAY_TOP                                      ; First row we can draw below the scanner
                        sta     zCeiling                                       ; The group now reaches the top of the field
                        phx                                                    ; Save the particle slot as in the two-row case
                        lda     #PLAY_TOP*160+$8000                            ; Flag a single byte on row 32
                        bra     psAddress
psBelow                 lda     #SCREENH                                       ; Bottom bound lies just beyond row 199
                        sta     zFloor                                         ; Wait until the beam has left the display
                        phx
                        lda     #SCREENH*160-160+$8000                         ; Flag the start of row 199 instead
psAddress               sta     zTemp01                                        ; Hold the row offset and any clip flag
                        tya                                                    ; Recover the horizontal position
                        xba                                                    ; Two pixels per byte times 128 units per pixel
                        and     #255                                           ; The high byte is the column we need
                        clc
                        adc     zTemp01                                        ; Add it to the selected row
                        ldy     zSparkNext                                     ; Next free word in the new list
                        sta     sparkAddr,y                                    ; Append only visible sparks
                        plx                                                    ; Go back to the movement arrays
                        iny
                        iny                                                    ; Move past this two-byte address
                        sty     zSparkNext                                     ; Point at the next free space
psNext                  inx
                        inx                                                    ; Advance the particle even if it was clipped
                        cpx     zTemp00                                        ; Finished all the sparks left after fading?
                        bcc     psLoop
                        lda     zSparkNext                                     ; Get the final write position
                        sec
                        sbc     zTemp02                                        ; Subtract the starting offset of this half
                        sta     zSparkNext                                     ; Publish the actual number of bytes to paint
                        plb                                                    ; Restore the caller's bank
                        rtl

; Run both passes only after waiting for the whole overlap chain.
; Use the same byte list for paint and the following erase.
eraseSparks             entry
                        lda     zSparkEnd                                      ; How long was the list we drew last time?
                        beq     esDone                                         ; Skip the bank switch for an empty list
                        phb                                                    ; Save the game bank
                        phk
                        plb                                                    ; Make sparkAddr accessible
                        stz     zSparkEnd                                      ; Consume this list once, A still has its length
                        clc
                        adc     sparkPage                                      ; Add the start to find the first free word
                        tay                                                    ; Work backwards from there
                        short   m                                              ; One byte paints or erases a pair of pixels
                        lda     #0                                             ; Choose black for the erase pass
                        bra     spNext                                         ; Use the very same stores as drawSparks
                        long    m                                              ; Tell Orca/M the return path uses 16-bit A
esDone                  rtl

drawSparks              entry
                        lda     zSparkNext                                     ; How many address bytes survived clipping?
                        beq     esDone                                         ; Nothing new to draw, keep the current page
                        phb
                        phk
                        plb                                                    ; Switch to the bank holding the two lists
                        sta     zSparkEnd                                      ; Keep this length for the next erase
                        lda     sparkPage                                      ; Read the old page offset
                        eor     #SPARK_END                                     ; Switch to the half filled by the planner
                        sta     sparkPage                                      ; This is now the picture on screen
                        clc
                        adc     zSparkEnd                                      ; Find the end of the active list
                        tay                                                    ; Start one word beyond the last address
                        short   m                                              ; Write one pixel pair at a time
                        lda     zSparkInk                                      ; Use the colour selected by planSparks
spNext                  dey                                                    ; Step back to the last unprocessed address
                        dey
                        ldx     sparkAddr,y                                    ; X is an offset from the start of the screen
                        bmi     spClip                                         ; Bit 15 set means only one row survived
                        sta     >SCREEN_BASE,x                                 ; Top pair of pixels
                        sta     >SCREEN_BASE+160,x                             ; Same two pixels one scan line down
spCheck                 cpy     sparkPage                                      ; Have we reached the start of this half?
                        bne     spNext                                         ; Continue back to the first entry
                        long    m                                              ; Restore word operations
                        plb                                                    ; Give the game back its data bank
                        rtl
spClip                  sta     >SCREEN_BASE-$8000,x                           ; Subtract the flag in the address calculation
                        bra     spCheck                                        ; Skip the second store on either clipped edge

                        copy    src/sprites/sparks.asm                         ; Base speeds, small variations and fade counts
                        END
