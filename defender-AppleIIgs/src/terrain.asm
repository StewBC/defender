                        copy    src/globals.asm
                        mcopy   src/macros.asm

TERRAIN                 START
                        using   GAMEDATA
                        using   VARIABLES

; The landscape starts as one height every eight world pixels. Fill in the
; seven missing heights between neighbours, then work out which screen
; bytes will draw each pair of pixels. We do both jobs before play starts.
; Expand the 320 control points once. Carry the fractional height between
; pixels, rounding to the nearest row. The same bytes place the humans.
tgHeight                equ     zTemp00                                        ; Current screen row of the ridge
tgDelta                 equ     zTemp01                                        ; Distance between the two heights
tgStep                  equ     zTemp02                                        ; Move one row down (+1) or up (-1)
tgError                 equ     zTemp03                                        ; How much of a step we have built up so far
tgLeft                  equ     zTemp04                                        ; Pixels still to fill in this strip

terrainInit             entry
                        ldx     #0                                             ; X counts individual world pixels
                        ldy     #0                                             ; Y indexes the height words in dt_ground
tiStrip                 lda     dt_ground,y                                    ; Start at the left end of this strip
                        sta     tgHeight                                       ; Keep a working copy of the height
                        iny
                        iny                                                    ; Move to the next control point
                        cpy     #NUM_STRIPS*2                                  ; Have we run out of points?
                        bcc     tiNext                                         ; Still within the table
                        ldy     #0                                             ; Join the last strip to the first height
tiNext                  lda     #1                                             ; Assume the ridge goes down the screen
                        sta     tgStep
                        lda     dt_ground,y                                    ; Get the height we need to reach
                        sec
                        sbc     tgHeight                                       ; Find the change over the eight pixels
                        bpl     tiSlope                                        ; Zero or positive means level or downhill
                        dec     tgStep
                        dec     tgStep                                         ; Change +1 to -1 for an uphill step
                        eor     #$FFFF                                         ; Invert the negative distance
                        inc     a                                              ; Add one to get its positive magnitude
tiSlope                 sta     tgDelta                                        ; Use this distance for either direction
                        lda     #STRIP_W/2                                     ; Start halfway to a step to round to nearest
                        sta     tgError
                        lda     #STRIP_W                                       ; Eight pixels separate the control points
                        sta     tgLeft

; A rise of three rows over eight pixels adds three to tgError at each
; pixel. Whenever we reach eight, move up a row and carry the remainder
; into the next pixel. The same rule works on the way down.
tiPixel                 short   m                                              ; Each terrain height fits in one byte
                        lda     tgHeight                                       ; Take the row for this pixel
                        sta     groundY,x                                      ; Store it at the actual world coordinate
                        long    m                                              ; Do the slope arithmetic in 16 bits
                        inx                                                    ; Move to the next world pixel
                        lda     tgError                                        ; Pick up the unfinished part of the step
                        clc
                        adc     tgDelta                                        ; Add our share of the slope
                        cmp     #STRIP_W                                       ; Enough for one whole step?
                        bcc     tiSame                                         ; No, leave the height alone
                        sbc     #STRIP_W                                       ; CMP left carry set, subtract exactly eight
                        sta     tgError                                        ; Save the part we have yet to use
                        lda     tgHeight                                       ; Which row are we on now?
                        clc
                        adc     tgStep                                         ; Go up or down by one row
                        sta     tgHeight                                       ; Use the new height on the next pixel
                        bra     tiAdvance
tiSame                  sta     tgError                                        ; Save the fraction even when we stay level
tiAdvance               dec     tgLeft                                         ; One fewer pixel in this strip
                        bne     tiPixel                                        ; Still between this pair of points?
                        cpx     #WORLD_W                                       ; All 2560 heights in place?
                        bcc     tiStrip                                        ; Take the next pair if there is more

; Copy one screen after the last strip so the inner loop never wraps.
                        ldx     #SCREENW-2                                     ; Start at the last pair of the first screen
tiCopy                  lda     groundY,x                                      ; Read two adjacent heights together
                        sta     groundY+WORLD_W,x                              ; Repeat them just past the end of the world
                        dex
                        dex                                                    ; Back up two pixels at a time
                        bpl     tiCopy                                         ; Include the pair at X 0 and 1

                        jsl     compileLine                                    ; Build the drawing lists in the GROUND bank
                        rts

; Called after the old foreground has been erased. An intact planet needs
; its ridge, a dying one flashes white and a bare one can still have
; pieces in flight.
drawTerrain             entry
                        lda     zGone                                          ; Does this player still have a planet?
                        beq     tgIntact                                       ; Draw the usual brown ridge
                        lda     oldGone                                        ; Was the previous picture intact?
                        beq     tgFlash                                        ; The old ridge still needs attention
                        lda     zDebris                                        ; How long until the last fragment vanishes?
                        cmp     #FLASH_END                                     ; The flash ends six updates into the effect
                        bcc     tgDebris                                       ; Past the final clear, only shards remain
tgFlash                 jsl     paintLine                                      ; Draw the flash or retire the old skyline
tgDebris                jmp     drawDebris                                     ; Finish with the pieces prepared for this frame
tgIntact                jsl     paintLine                                      ; Repaint even at rest to fill any holes
                        rts

; Sample the last intact view at the centre of each ten-pixel strip.
; Bias Y here so the pose table can use unsigned byte displacements.
breakGround             entry
                        lda     #DEBRIS_TICKS                                  ; Allow 270 updates for the whole breakup
                        sta     zDebris
                        lda     zStarCam                                       ; Save the camera within one screen width
                        sta     zDebrisCam                                     ; The pieces will move as the camera scrolls
                        ldx     #0                                             ; First of 32 debris slots
                        lda     zCamX                                          ; Take the left edge of the last view
                        clc
                        adc     #5                                             ; Start halfway across the first ten pixels
bgChunk                 tay                                                    ; Y indexes the expanded heights
                        lda     groundY,y                                      ; The extra screen handles a seam crossing
                        and     #255                                           ; Keep just this pixel's row
                        sec
                        sbc     #128                                           ; Cancel the 128 built into the motion table
                        sta     debrisY,x                                      ; Save the starting height for this piece
                        tya                                                    ; Get the previous sample's position
                        clc
                        adc     #10                                            ; Advance to the next strip centre
                        inx
                        inx                                                    ; One word for each starting height
                        cpx     #DEBRIS_END                                    ; Sampled all 32 positions?
                        bcc     bgChunk                                        ; Continue across the screen
                        rts

; Three widths, four starting nibbles. Anchor the final word at X 316
; so the short masks at the right edge never touch the following row.
shardMask               dc      i2'$00F0,$000F,$F000,$0F00'                    ; One pixel at any of four positions in a word
                        dc      i2'$00FF,$F00F,$FF00,$0F00'                    ; Two pixels, clipped if we start at the last
                        dc      i2'$F0FF,$FF0F,$FF00,$0F00'                    ; Three pixels, also clipped on the right
shardColor              dc      i2'$1111,$9999,$FFFF'                          ; Fade from white through grey to dark brown

; Prepare a separate list of visible pieces before the beam chase. The old
; list stays intact until eraseDebris runs. The motion table holds 32
; words for each 30 Hz pose, used twice at 60 Hz.
planDebris              entry
                        stz     zDebrisNext                                    ; Start with no new pieces
                        lda     zDebris                                        ; Is the effect still running?
                        bne     pdActive                                       ; There is a pose to read
                        rts
pdActive                lda     zDebrisCam                                     ; Where was the camera at the explosion?
                        sec
                        sbc     zStarCam                                       ; Subtract where it is now
                        sta     zTemp00                                        ; Apply the same scroll to every piece
                        lda     #DEBRIS_TICKS                                  ; Start with the full lifetime
                        sec
                        sbc     zDebris                                        ; Take off the time left to get elapsed updates
                        and     #$FFFE                                         ; Round down to an even update
                        asl     a                                              ; Five shifts multiply that by 32
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        sta     zTemp01                                        ; Each pair of updates advances 64 bytes
                        stz     zTemp02                                        ; Begin with the first starting height
pdChunk                 ldx     zTemp01                                        ; Index this piece in the current pose
                        lda     >shardPose,x                                   ; Read a word from the other bank
                        bmi     pdNext                                         ; Bit 15 means this piece has faded away
                        jsr     pdPlace                                        ; Clip it and prepare its ink and address
pdNext                  inc     zTemp01
                        inc     zTemp01                                        ; Next pose word
                        inc     zTemp02
                        inc     zTemp02                                        ; Next starting height
                        lda     zTemp02
                        cmp     #DEBRIS_END                                    ; Visited all 32 pieces?
                        bcc     pdChunk                                        ; Continue even after some have faded
                        rts

; tools/mkground.py packs each pose into a word. Bits 0..8 give the centre
; X, 9..10 the width minus one, 11..12 the height and 13..14 the shade.
; Swapping the bytes makes the upper fields easy to pick out.
pdPlace                 sta     zTemp03                                        ; Keep the pose for the other fields
                        xba                                                    ; Bring the upper byte down
                        and     #$18                                           ; Isolate the two height bits
                        lsr     a                                              ; Shift them into position
                        lsr     a
                        lsr     a
                        sta     zTemp04                                        ; Height is one to three screen rows
                        txa                                                    ; Turn the pose word offset into a byte offset
                        lsr     a                                              ; One vertical offset for every pose word
                        tax
                        lda     >shardOffset,x                                 ; Get the motion of the top edge
                        and     #255                                           ; Keep just this piece's byte
                        ldx     zTemp02                                        ; Index the height sampled at breakup
                        clc
                        adc     debrisY,x                                      ; Add the starting height and cancel the bias
                        cmp     #SCREENH                                       ; Does it start below the screen?
                        bcs     pdOutside                                      ; Nothing to draw
                        cmp     #PLAY_TOP                                      ; Is the top clear of the HUD?
                        bcs     pdBottom                                       ; Check the other end of the piece
                        sec
                        sbc     #PLAY_TOP                                      ; Find how far the top lies above the field
                        clc
                        adc     zTemp04                                        ; Keep only rows below that boundary
                        bmi     pdOutside                                      ; Completely above the field?
                        beq     pdOutside                                      ; Or ending just at the boundary?
                        sta     zTemp04                                        ; Remember the shortened height
                        lda     #PLAY_TOP                                      ; Begin on the first safe row
pdBottom                sta     zTemp05                                        ; Save the clipped top
                        clc
                        adc     zTemp04                                        ; Step just past the bottom of the piece
                        cmp     #SCREENH+1                                     ; Row 200 is a valid stopping point
                        bcc     pdColumn                                       ; Fits without clipping the bottom
                        lda     #SCREENH                                       ; Otherwise stop just after row 199
                        sec
                        sbc     zTemp05                                        ; Count the remaining visible rows
                        sta     zTemp04                                        ; Keep this height for drawing and erasing
                        bra     pdColumn
pdOutside               rts

pdColumn                lda     zTemp03                                        ; Recover the pose word
                        and     #$01FF                                         ; Nine bits hold the centre within one screen
                        clc
                        adc     zTemp00                                        ; Scroll it with the camera
                        bpl     pdPositive                                     ; Still at or to the right of pixel 0?
                        clc
                        adc     #SCREENW                                       ; Wrap negative positions in from the right
pdPositive              cmp     #SCREENW                                       ; Did it cross the other edge?
                        bcc     pdCenter
                        sbc     #SCREENW                                       ; Wrap back into the first 320 pixels
pdCenter                sta     zTemp06                                        ; Save the centre until we know the width
                        lda     zTemp03                                        ; Get the width field next
                        xba                                                    ; Bring it to the bottom byte
                        and     #6                                             ; Isolate the encoded width in bits 1 and 2
                        beq     pdWidth                                        ; One pixel needs no horizontal adjustment
                        ldy     zTemp06                                        ; Where is the centre?
                        beq     pdLeft                                         ; At X 0 we lose the leftmost pixel
                        dec     zTemp06                                        ; Wider shapes start just left of centre
                        bra     pdWidth
pdLeft                  dec     a
                        dec     a                                              ; Reduce the visible width by one pixel
pdWidth                 asl     a                                              ; Scale the width index for four mask words
                        asl     a
                        sta     zTemp07                                        ; Eight bytes per group of four masks
                        lda     zTemp06                                        ; Get the leftmost visible pixel
                        cmp     #318                                           ; Would a word run past the end of the row?
                        bcc     pdNormal                                       ; Ordinary byte alignment will do
                        and     #3                                             ; Keep the position within the final four pixels
                        ldy     #316                                           ; Back up to the last complete word
                        sty     zTemp06                                        ; Anchor the write at bytes 158 and 159
                        bra     pdMask
pdNormal                and     #1                                             ; Even or odd pixel within the first byte?
pdMask                  asl     a                                              ; Two bytes per mask
                        ora     zTemp07                                        ; Combine pixel position and width
                        tax
                        ldy     zDebrisNext                                    ; Append to the list of visible pieces
                        lda     shardMask,x                                    ; Ones mark the pixels we want to draw
                        eor     #$FFFF                                         ; Invert it to select the background instead
                        sta     debrisKeep,y                                   ; Keep this part of the old screen word
                        lda     zTemp03                                        ; Pick out the last field in the pose
                        xba                                                    ; Bring the shade down to the low byte
                        and     #$60                                           ; Keep the two colour bits
                        lsr     a                                              ; Shift down to an even table offset
                        lsr     a
                        lsr     a
                        lsr     a
                        tax
                        lda     shardColor,x                                   ; Get a word filled with the chosen colour
                        eor     debrisKeep,y                                   ; Invert the colour under the background mask
                        and     shardColor,x                                   ; Keep the ink only inside the piece
                        sta     debrisInk,y                                    ; Ready to OR over the masked background
                        lda     zTemp04                                        ; Get the visible height
                        sta     debrisHeight,y                                 ; Remember how many rows to paint
                        lda     zTemp05                                        ; First row on the screen
                        asl     a                                              ; Double it for the row-address table
                        tax
                        lda     zTemp06                                        ; Get the safe starting pixel
                        lsr     a                                              ; Two pixels per byte
                        clc
                        adc     dt_rows,x                                      ; Add the row address
                        sta     debrisNext,y                                   ; Save the destination for the beam chase
                        inc     zDebrisNext
                        inc     zDebrisNext                                    ; Advance by one word in each list
                        rts

; Erase before repairing stars. The new camera and orientation may
; change both the address and the number of rows in a shard.
eraseDebris             entry
                        ldy     zDebrisEnd                                     ; The caller found a nonempty erase list
                        stz     zDebrisEnd                                     ; Retire it before the next drawing pass
edLoop                  dey
                        dey                                                    ; Step backwards one piece at a time
                        ldx     debrisAddress,y                                ; Use the address we really drew at
                        lda     #0                                             ; Black clears the whole screen word
                        sta     SCREEN_ROW_BASE,x                              ; Even the shortest piece occupied one row
                        lda     debrisRows,y                                   ; How tall was it on that pass?
                        dec     a                                              ; First row is done
                        beq     edNext                                         ; One row was enough
                        dec     a
                        beq     edTwo                                          ; Two rows leave zero in A for the next store
                        lda     #0                                             ; Three rows need a fresh word of black
                        sta     >SCREEN_ROW_BASE+320,x                         ; Clear two rows below the first
edTwo                   sta     >SCREEN_ROW_BASE+160,x                         ; And the row in between
edNext                  cpy     #0                                             ; Have we reached the first record?
                        bne     edLoop                                         ; Keep clearing until the list is empty
                        rts

drawDebris              ldy     zDebrisNext                                    ; Take the list we prepared before waiting
                        sty     zDebrisEnd                                     ; This many pieces will need erasing next time
                        beq     ddDone                                         ; None survived the clipping or fade
ddChunk                 dey
                        dey                                                    ; Back up one word to the next piece
                        lda     debrisNext,y                                   ; Where do we draw it?
                        sta     debrisAddress,y                                ; Remember this address for the next erase
                        tax                                                    ; X addresses the top row
                        lda     debrisHeight,y                                 ; How many rows remain after clipping?
                        sta     debrisRows,y                                   ; The erase needs that exact height too
                        cmp     #2
                        bcc     ddOne                                          ; A single row goes straight to the top
                        beq     ddTwo                                          ; For two, begin one row down
                        lda     >SCREEN_ROW_BASE+320,x                         ; Start the tallest piece at its bottom
                        and     debrisKeep,y                                   ; Preserve neighbouring pixels
                        ora     debrisInk,y                                    ; Add the visible part of the piece
                        sta     >SCREEN_ROW_BASE+320,x                         ; Store the combined screen word
ddTwo                   lda     >SCREEN_ROW_BASE+160,x                         ; Draw this row for heights of two and three
                        and     debrisKeep,y
                        ora     debrisInk,y
                        sta     >SCREEN_ROW_BASE+160,x
ddOne                   lda     SCREEN_ROW_BASE,x                              ; Every visible piece reaches this row
                        and     debrisKeep,y                                   ; Apply the same mask all the way up
                        ora     debrisInk,y                                    ; Add the same colour on each row
                        sta     SCREEN_ROW_BASE,x
                        cpy     #0                                             ; Was that the first entry?
                        bne     ddChunk                                        ; Continue through the list
ddDone                  rts

                        END

; Keep the compiled lists with their hot loops in a separate bank.
; Change DBR only for these calls. Direct page and screen stay shared.
GROUND                  START   GROUND
                        using   GAMEDATA
                        using   VARIABLES
compileLine             entry
                        phb                                                    ; Save the caller's data bank
                        phk                                                    ; Push the bank this code lives in
                        plb                                                    ; Use it to reach the local drawing tables
; Precompute horizontal pairs starting at both even and odd world X.
; lineStart[2*x] points into the appropriate list for a one-pixel pan.
                        stz     zTemp05                                        ; First byte along the ridge
                        ldy     #0                                             ; Start at the beginning of the drawing lists
                        ldx     #0                                             ; Pair world pixels 0 and 1, then 2 and 3
                        jsr     tiPhase                                        ; Build the copy for even camera positions
                        ldx     #1                                             ; Now start with 1 and 2, then 3 and 4
                        stz     zTemp05                                        ; First pair again belongs at byte 0
                        jsr     tiPhase                                        ; Append the odd copy without resetting Y
                        plb                                                    ; Restore the caller's data bank
                        rtl                                                    ; Long return to terrainInit

; A screen byte holds two pixels. Level ground puts both on the same row,
; so one store draws them. A slope needs one store on each of two rows. Y
; counts bytes in the lists, X counts pixels in the world.
tiPhase                 entry
tiPair                  jsr     tiStart                                        ; Mark where this pair starts in the lists
                        lda     >groundY,x                                     ; Read both heights across the bank boundary
                        and     #$FF                                           ; Start with the left pixel's row
                        jsr     tiAddress                                      ; Save the first destination in lineAddr
                        short   m                                              ; Compare just one height at a time
                        lda     >groundY,x                                     ; Take the left height
                        cmp     >groundY+1,x                                   ; Is the right pixel on the same row?
                        long    m                                              ; Return to words without changing equality
                        bne     tiSplit                                        ; Different heights need separate destinations
                        lda     #$00AA                                         ; Colour both halves of the byte brown
                        bra     tiInk                                          ; A single entry covers this pair
tiSplit                 lda     #$00A0                                         ; Only the left pixel belongs on this row
                        sta     lineInk,y                                      ; Store colour $A in the high nibble
                        iny
                        iny                                                    ; Make room for the second destination
                        lda     >groundY,x                                     ; Read both heights together again
                        xba                                                    ; Bring the right height into the low byte
                        and     #$FF                                           ; Discard the left one
                        jsr     tiAddress                                      ; Same horizontal byte, different screen row
                        lda     #$000A                                         ; Colour just the right pixel this time
tiInk                   sta     lineInk,y                                      ; Save the ink alongside its destination
                        iny
                        iny                                                    ; Move to the next word in both lists
                        inc     zTemp05                                        ; One screen byte accounts for both pixels
                        inx
                        inx                                                    ; Skip the pair we just processed
                        cpx     #WORLD_W+SCREENW                               ; Include the duplicated screen at the seam
                        bcc     tiPair                                         ; Keep pairing as long as we have heights

; Each pair comes here once. Falling through after the final pair also
; gives us an end marker. Subtracting any two start offsets tells us how
; much of the list lies between them.
tiStart                 phx                                                    ; Save the current world pixel
                        txa
                        asl     a                                              ; Two bytes per entry in lineStart
                        tax
                        tya                                                    ; Y tells us how much list space we have used
                        sta     lineStart,x                                    ; Record the starting offset for this camera X
                        plx                                                    ; Restore the pixel index
                        rts

tiAddress               phx                                                    ; Keep our place in groundY
                        asl     a                                              ; Double the height for the row table
                        tax
                        lda     >dt_rows,x                                     ; Read the row start from the game bank
                        sec
                        sbc     #$2000                                         ; Take out the screen base, added at draw time
                        clc
                        adc     zTemp05                                        ; Add the horizontal byte within the world
                        sta     lineAddr,y                                     ; Keep this offset beside its colour
                        plx                                                    ; Return the world X unchanged
                        rts

; X in the list is a world byte. Patch the base once per pass, as in
; Time Pilot's blankers. Byte stores never clear a neighbour on a slope.
; Skip the clear at rest. Repaint to repair holes from foreground erases.
; Enter a group of four stores at the remainder, then run full groups.
paintLine               entry
                        phb                                                    ; Save the game's data bank
                        phk                                                    ; Select the bank containing the drawing lists
                        plb
; A stationary white flash covers exactly the old line. Redraw it
; directly, leaving time for overlapping death and planet sounds.
                        lda     zGone                                          ; Is this a normal mountain pass?
                        beq     tgScroll                                       ; Yes, check for camera movement
                        lda     zDebris                                        ; How much of the breakup is left?
                        cmp     #FLASH_END+1                                   ; Is the white flash over?
                        bcc     tgRemove                                       ; Clear the final line even if we never moved
tgScroll                lda     zOldCam                                        ; Where was the ridge last time?
                        cmp     zCamX                                          ; Still looking at the same ground?
                        beq     tgPaint                                        ; Repaint in place without blanking first
; On loss remove the last painted line even at rest, exactly once.
tgRemove                lda     zOldCam                                        ; Use the camera that drew the old line
                        asl     a                                              ; One word in lineStart per world pixel
                        tax
                        ldy     lineStart,x                                    ; First record for the old view
                        lda     lineStart+SCREENW*2,x                          ; First record a whole screen farther along
                        sta     zGroundEnd                                     ; Stop just before this offset

; Each list address includes the horizontal position in the world.
; Subtract the camera in bytes to bring it back onto the screen. Inverting
; a number and adding 1 negates it, so add $2001 to include the screen
; base too.
                        lda     zOldCam                                        ; Get the old camera position
                        lsr     a                                              ; Two world pixels per screen byte
                        eor     #$FFFF                                         ; Invert all sixteen bits
                        clc
                        adc     #$2001                                         ; A now holds $2000 minus the camera byte
                        sta     tgClear0+1                                     ; Skip the STA opcode and patch its address
                        sta     tgClear1+1                                     ; Set the same base for all four stores
                        sta     tgClear2+1
                        sta     tgClear3+1                                     ; The bank byte stays at $01
                        lda     zGroundEnd                                     ; End of this view's list
                        sec
                        sbc     lineStart,x                                    ; Subtract the start to get its byte length
                        and     #6                                             ; Remainder in words, doubled for the jump table
                        tax
                        short   m                                              ; Only A needs to shrink to a byte
                        lda     #0                                             ; Use black for every store
                        jmp     (tgClearEntry,x)                               ; Clear any partial group before the full groups
tgClearEntry            dc      a2'tgClearAt0,tgClearAt3,tgClearAt2,tgClearAt1'

; A remainder of one jumps straight to the fourth store. Two starts at the
; third, three at the second. All passes after that clear four entries for
; the price of one end test.
tgClearAt0              ldx     lineAddr,y                                     ; Get the first offset including its row
tgClear0                sta     SCREEN_BASE,x                                  ; The patched base accounts for the old camera
                        iny
                        iny                                                    ; Advance one word in the address list
tgClearAt1              ldx     lineAddr,y                                     ; Three entries left in this pass
tgClear1                sta     SCREEN_BASE,x
                        iny
                        iny
tgClearAt2              ldx     lineAddr,y                                     ; Two entries left
tgClear2                sta     SCREEN_BASE,x
                        iny
                        iny
tgClearAt3              ldx     lineAddr,y                                     ; Last entry of this pass
tgClear3                sta     SCREEN_BASE,x
                        iny
                        iny
                        cpy     zGroundEnd                                     ; Have we cleared the entire old view?
                        bcc     tgClearAt0                                     ; Do four more at a time
                        long    m                                              ; Restore 16-bit A
                        lda     zGone                                          ; Is there still a planet?
                        beq     tgPaint                                        ; Draw the new view
                        lda     zDebris                                        ; Check for a flash in progress
                        cmp     #FLASH_END+1
                        bcs     tgPaint                                        ; White skyline still needed
                        plb                                                    ; Otherwise restore the game's data bank
                        rtl                                                    ; Leave the cleared ground for the debris

tgPaint                 lda     zCamX                                          ; Use the new camera for the replacement ridge
                        asl     a                                              ; Index one word per world pixel
                        tax
                        ldy     lineStart,x                                    ; Start of this view in the drawing lists
                        lda     lineStart+SCREENW*2,x                          ; Look ahead 320 pixels for the end
                        sta     zGroundEnd                                     ; The last record comes just before this
                        lda     zCamX                                          ; Calculate the new base as for the old view
                        lsr     a                                              ; Convert the camera to whole bytes
                        eor     #$FFFF                                         ; Invert it
                        clc
                        adc     #$2001                                         ; Include the extra one to complete negation
                        sta     tgDraw0+1                                      ; Adjust the four colour stores together
                        sta     tgDraw1+1
                        sta     tgDraw2+1
                        sta     tgDraw3+1
                        sta     tgWhite+1                                      ; Give the white flash the same camera base
                        lda     zGone                                          ; Did we lose the planet?
                        bne     tgBright                                       ; Use white for the flash
                        lda     zGroundEnd                                     ; Ordinary drawing starts with the list length
                        sec
                        sbc     lineStart,x                                    ; Count bytes from the first record
                        and     #6                                             ; Select zero to three initial stores
                        tax
                        short   m                                              ; Only the low byte of each ink word is used
                        jmp     (tgDrawEntry,x)                                ; Enter the loop at the matching store
tgDrawEntry             dc      a2'tgDrawAt0,tgDrawAt3,tgDrawAt2,tgDrawAt1'
tgDrawAt0               ldx     lineAddr,y                                     ; Get the row and horizontal offset
                        lda     lineInk,y                                      ; Fetch the packed pair of pixels
tgDraw0                 sta     SCREEN_BASE,x                                  ; Paint one byte at the adjusted screen address
                        iny
                        iny                                                    ; Move ahead one word in both lists
tgDrawAt1               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw1                 sta     SCREEN_BASE,x
                        iny
                        iny
tgDrawAt2               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw2                 sta     SCREEN_BASE,x                                  ; Third store of a full pass
                        iny
                        iny
tgDrawAt3               ldx     lineAddr,y
                        lda     lineInk,y
tgDraw3                 sta     SCREEN_BASE,x                                  ; Fourth store before checking the end
                        iny
                        iny
                        cpy     zGroundEnd                                     ; Has the entire camera view been drawn?
                        bcc     tgDrawAt0                                      ; Another four records fit
                        long    m                                              ; Restore the accumulator width
                        plb                                                    ; Restore the original data bank
                        rtl                                                    ; Return across the bank boundary

; Three NeXT ticks with a white skyline. Keep only the occupied
; nibbles of the normal brown line through both camera parities.
tgBright                short   m                                              ; Paint one byte at a time
tgWhiteLoop             ldx     lineAddr,y                                     ; Use the normal list for this camera position
                        lda     lineInk,y                                      ; Each brown pixel has the value $A
                        lsr     a                                              ; Shift each $A down to $5
                        and     #$11                                           ; Keep only bit 0 of each pixel, giving white
tgWhite                 sta     SCREEN_BASE,x                                  ; Paint one or both pixels in the usual place
                        iny
                        iny
                        cpy     zGroundEnd                                     ; Reached the end of the visible ridge?
                        bcc     tgWhiteLoop                                    ; Keep turning brown into white
                        long    m                                              ; Return to word operations
                        plb                                                    ; Restore the game bank
                        rtl

; One list per X parity, at most two records per adjacent pixel pair.
lineStart               ds      WORLD_W*2+SCREENW*2+4                          ; First record for each possible camera position
lineAddr                ds      WORLD_W*4+SCREENW*4                            ; Screen row offset plus the world byte
lineInk                 ds      WORLD_W*4+SCREENW*4                            ; Brown pixels for that address

bomberSine              entry
                        copy    src/sprites/sine.asm                           ; Bomber flight paths share this bank
jumpArt                 entry
                        copy    src/sprites/jump.asm                           ; Ship assembly poses for hyperspace
                        copy    src/sprites/ground.asm                         ; Motion and fade tables for the flying shards
                        END
