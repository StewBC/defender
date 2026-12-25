                        copy    src/globals.asm
                        mcopy   src/macros.asm

LASER                   START
                        using   GAMEDATA
                        using   VARIABLES

; Like WCLaser, shots travel in view coordinates even during a flip.
; Two 60 Hz refreshes per pose. With a 72-pixel final beam, the tail
; travels 153 pixels right or 168 left in 17 moves from the usual noses.
; Round to 9 and 10 pixels per move and land the last tip on the edge,
; including the small overshoot of the ship's slide after a reversal.
BEAM_WIDTH              equ     72                                             ; Length at full stretch in screen pixels
SHOT_LIFE               equ     18                                             ; Nine poses at two updates apiece
stepShots               entry
                        ldx     #SHOT_END-2                                    ; Walk backwards through the six laser slots
ssNext                  lda     shotAge,x                                      ; Age zero marks an unused slot
                        beq     ssSkip                                         ; No shot to move
                        cmp     #SHOT_LIFE                                     ; Has it used all eighteen updates?
                        bcc     ssMove                                         ; Still time for another move
                        stz     shotAge,x                                      ; Free the slot before testing the fire key
                        dec     zActiveShots                                   ; One fewer laser in flight
                        bra     ssSkip                                         ; Leave the old screen address for eraseShots
ssMove                  inc     shotAge,x                                      ; Advance the age first
                        lda     shotAge,x
                        cmp     #SHOT_LIFE                                     ; About to draw the very last pose?
                        bne     ssTravel                                       ; Use the normal speed on earlier updates
; Shots fired during the slide may already have reached the edge.
; Let those keep travelling offscreen without pulling the beam back.
                        lda     shotDX,x                                       ; Follow the direction set when this shot began
                        bmi     ssEndLeft                                      ; A negative step goes left
                        lda     shotX,x                                        ; Position of the trailing end
                        cmp     #SCREENW-BEAM_WIDTH                            ; A tail at 248 puts the last pixel at 319
                        bcs     ssTravel                                       ; Already there or farther, keep moving
                        lda     #SCREENW-BEAM_WIDTH                            ; Otherwise land the last tip against the edge
                        bra     ssStore
ssEndLeft               lda     shotX,x                                        ; Leftward shots measure from the right end
                        cmp     #BEAM_WIDTH+1                                  ; A tail at 72 reaches pixel 0
                        bmi     ssTravel                                       ; Keep travelling if already at 72 or farther left
                        lda     #BEAM_WIDTH                                    ; Put the last two pixels at 0 and 1
                        bra     ssStore
ssTravel                lda     shotX,x                                        ; Take the old tail position
                        clc
                        adc     shotDX,x                                       ; Add the signed speed even if the ship flipped
ssStore                 sta     shotX,x                                        ; Keep it relative to the screen
ssSkip                  dex
                        dex                                                    ; Back up one word
                        bpl     ssNext                                         ; Visit all the live slots before new shots
                        lda     zPressed                                       ; Only a fresh key press can fire
                        bit     #IN_FIRE                                       ; Was Space pressed on this update?
                        beq     ssDone
                        ldx     #0                                             ; Look for a free slot starting at the front
ssFree                  lda     shotAge,x                                      ; Is there a laser here already?
                        beq     ssStart                                        ; Zero age leaves room for this one
                        inx
                        inx                                                    ; Advance to the next shot
                        cpx     #SHOT_END                                      ; Have we tried all six?
                        bcc     ssFree                                         ; Keep looking, otherwise drop this request
ssDone                  rts
ssStart                 jsr     playLaser                                      ; Play the sound only when we found room
                        inc     zActiveShots                                   ; Count this shot as live
                        inc     shotAge,x                                      ; Move from free to the first update
                        lda     zShipY                                         ; Start at the top of the ship
                        clc
                        adc     #4                                             ; The gun is four rows down
                        sta     shotY,x                                        ; Keep this row even when the ship climbs
                        lda     zShipX                                         ; Take the left edge of the hull
                        ldy     zFacing                                        ; Which way is its nose pointing?
                        bne     ssLeft                                         ; Left uses the hull edge as the exclusive end
                        clc
                        adc     #SHIP_W                                        ; Right starts just beyond the last hull pixel
                        ldy     #9                                             ; Move nine pixels right on each update
                        bra     ssNose
ssLeft                  ldy     #-10                                           ; Move the tail ten pixels left per update
ssNose                  sta     shotX,x                                        ; Remember the muzzle position
                        tya                                                    ; Take the signed step from Y
                        sta     shotDX,x                                       ; Keep it for the life of this shot
                        inc     zShotCycle                                     ; Advance the colour for the next selection
                        lda     zShotCycle
                        cmp     #28                                            ; Seven colours, four counts each
                        bcc     ssColor
                        stz     zShotCycle                                     ; Wrap around to the beginning
                        lda     #0
ssColor                 lsr     a                                              ; Divide the counter by two
                        and     #$FFFE                                         ; Round down to a word offset, 0 through 12
                        sta     shotColor,x                                    ; Each shot remembers its own starting colour
                        rts

; The previous byte range survives expiry, clipping and immediate reuse.
; Hull and laser ranges share a group. Consumed records become zero.
eraseShots              entry

; The old beam may start or end halfway through a screen byte. Blank every
; byte it touched, including the gaps. The other members of the group put
; back any background or sprites we clear along with it.
                        ldy     #SHOT_END-2                                    ; Start with the last slot
esNext                  lda     shotAddress,y                                  ; Where did its old drawing begin?
                        beq     esSkip                                         ; Zero means it left no pixels
                        tax                                                    ; X indexes the screen
                        lda     shotLength,y                                   ; How many bytes need clearing?
                        lsr     a                                              ; Count whole words, odd byte left in carry
                        sta     zTemp00                                        ; Save the count without changing carry
                        lda     #0                                             ; Black clears four pixels at a time
                        sta     shotAddress,y                                  ; Consume the erase record once
                        bcc     esWords                                        ; Even length needs only word writes
                        short   m                                              ; For an odd length start with a byte
                        sta     SCREEN_ROW_BASE,x                              ; Clear the extra pair of pixels
                        long    m                                              ; Restore word writes
                        inx                                                    ; Start the words just past that byte
esWords                 lda     zTemp00                                        ; Any complete words left?
                        beq     esSkip                                         ; A short clipped beam may be done already
                        lda     #0                                             ; Load a word of black
esLoop                  sta     SCREEN_ROW_BASE,x                              ; Erase four pixels together
                        inx
                        inx                                                    ; Advance the screen address two bytes
                        dec     zTemp00                                        ; One fewer word to clear
                        bne     esLoop                                         ; Keep going to the end of this span
esSkip                  dey
                        dey                                                    ; Previous laser slot
                        bpl     esNext                                         ; Include the slot at zero
                        rts

; For the first pose, 13 is the full width. The pair 0,3 lights pixels 0
; through 2, then 5,6 lights just pixel 5. The gaps show the background.
; The last three poses share the 72-pixel pattern.
; Pairs of half-open pixel runs. These are the NeXT beam_scales at 1x,
; with touching runs coalesced. Each row ends in a two-pixel tip.
; The first word gives total width, the last pair is marked by -1.
beamOffset              dc      i2'0,22,56,94,132,170,208,208,208'             ; Byte offset of each pose in beamRuns
beamRuns                dc      i2'13,0,3,5,6,7,11,11,13,-1,-1'
                        dc      i2'23,0,1,2,3,4,6,7,8,9,11,12,21,21,23,-1,-1'
                        dc      i2'44,0,3,6,9,12,17,21,24,25,26,27,28,30,42,42,44,-1,-1'
                        dc      i2'39,0,2,3,5,6,8,11,13,14,15,16,18,20,37,37,39,-1,-1'
                        dc      i2'53,0,3,5,8,10,14,18,20,22,24,25,28,30,51,51,53,-1,-1'
                        dc      i2'63,0,3,6,9,12,17,21,24,26,28,30,33,36,61,61,63,-1,-1'
                        dc      i2'72,0,4,7,11,14,19,25,28,30,33,35,38,41,70,70,72,-1,-1'
shotInks                dc      i2'$2222,$7777,$5555,$3333,$6666,$4444,$1111,$2222'

; Build masked words before grouping the playfield. Keep the previous
; erase records live until the beam has passed both the old and new Y.
prepareShots            entry
                        stz     zBeamEnd                                       ; Start an empty list of screen words
                        lda     zFloor                                         ; Save the lower edge of the old drawing
                        sta     zOldFloor
                        lda     zCeiling                                       ; Save the top as well
                        sta     zOldCeiling                                    ; buildRanges will include both pictures
                        lda     zShipY                                         ; Start the new band with just the hull
                        sta     zCeiling                                       ; First occupied row
                        clc
                        adc     #SHIP_H                                        ; Allow the full ship height
                        sta     zFloor                                         ; First row below the hull
                        ldx     #SHOT_END-2                                    ; Visit the six shots from the last slot
dsLoop                  stz     nextAddress,x                                  ; No new erase record until we have a picture
                        lda     shotAge,x                                      ; How far along is this laser?
                        beq     dsSkip                                         ; Skip unused slots
                        stx     zShotSlot                                      ; Keep X safe while checking for hits
                        jsr     planBeam                                       ; Clip the beam and prepare its visible runs
                        ldx     zShotSlot                                      ; Resume with the slot we started on
dsSkip                  dex
                        dex                                                    ; Move back one laser
                        bpl     dsLoop                                         ; Combine all their rows with the ship
dsDone                  rts

; Turn ages 1,2 into offset 0, ages 3,4 into offset 2, and so on. Each
; entry in beamOffset is a word giving the start of one pose.
planBeam                dec     a                                              ; Count from zero
                        and     #$FFFE                                         ; Share a word between consecutive ages
                        tay
                        sty     zShotStep                                      ; Keep the pose for the colour changes
                        lda     beamOffset,y                                   ; Find the pattern of lit runs
                        tay
                        sty     zShotRun                                       ; Keep the offset of its width word
                        lda     shotY,x                                        ; Which row does the laser occupy?
                        cmp     zCeiling                                       ; Higher than the ship and earlier lasers?
                        bcs     dbBottom
                        sta     zCeiling                                       ; Raise the top of the group
dbBottom                cmp     zFloor                                         ; Within the current lower limit?
                        bcc     dbRow                                          ; Already covered
                        inc     a                                              ; Include this last row too
                        sta     zFloor                                         ; Keep the bottom one past the drawing
                        dec     a                                              ; Recover the beam's own row
dbRow                   asl     a                                              ; Two bytes per entry in dt_rows
                        tay
                        lda     dt_rows,y                                      ; Start of this line, including $2000
                        sta     zShotRow                                       ; Add the horizontal byte offset later
                        lda     shotX,x                                        ; Get the position of the tail
                        sta     zShotOrigin                                    ; Use it as the origin for all the lit runs
                        ldy     zShotRun                                       ; Point at the width of this pose
                        lda     shotDX,x                                       ; Read the signed step
                        sta     zShotDX                                        ; Keep it for hit order and mirroring
                        bmi     dbLeft                                         ; The negative step grows the beam to the left
                        lda     zShotOrigin                                    ; Rightward shots start at the tail
                        clc
                        adc     beamRuns,y                                     ; Add the complete width including gaps
                        sta     zTemp01                                        ; Save the first pixel beyond the right end
                        lda     zShotOrigin                                    ; A holds the unclipped left edge
                        bra     dbRange
dbLeft                  lda     zShotOrigin                                    ; Leftward shots end just before the tail
                        sta     zTemp01                                        ; Use the tail as the exclusive right edge
                        sec
                        sbc     beamRuns,y                                     ; Subtract the width to find the left edge

; Clip the outgoing rectangle before converting to byte addresses.
dbRange                 bpl     dbLow                                          ; Keep any nonnegative starting position
                        lda     #0                                             ; Clip a negative start to pixel 0
dbLow                   cmp     #SCREENW                                       ; Is the whole beam past the right edge?
                        bcs     dbOut                                          ; No pixels to plan
                        sta     zTemp00                                        ; Save the clipped left edge
                        lda     zTemp01                                        ; Test the exclusive right edge
                        bmi     dbOut                                          ; Negative leaves nothing visible
                        beq     dbOut                                          ; Zero also stops before pixel 0
                        cmp     #SCREENW                                       ; Does the beam extend past the screen?
                        bcc     dbHigh
                        lda     #SCREENW                                       ; Allow the last pixel at X 319
dbHigh                  sta     zTemp01                                        ; Keep both edges in pixels for collisions
                        jsr     hitTarget                                      ; Check the entire beam, including dark gaps
                        bcs     dbOut                                          ; A hit consumes the laser before drawing
                        lsr     zTemp00                                        ; Convert the left edge to a byte offset
                        lda     zTemp01                                        ; Get the exclusive right edge
                        inc     a                                              ; Round up so a single lit pixel counts
                        lsr     a                                              ; Two pixels per byte
                        sec
                        sbc     zTemp00                                        ; Subtract the first byte to find the length
                        sta     nextLength,x                                   ; Save how many bytes to blank next time
                        lda     zTemp00                                        ; Get the start within the row
                        clc
                        adc     zShotRow                                       ; Add the row's screen address
                        sta     nextAddress,x                                  ; Keep it apart from the previous erase list
                        ldy     shotColor,x                                    ; Take this laser's starting colour
                        lda     zShotStep                                      ; Check the pose offset
                        cmp     #12                                            ; Have we reached the full-length pattern?
                        bcc     dbInk                                          ; Earlier poses keep the original ink
                        iny
                        iny                                                    ; Advance one colour for the final three poses
dbInk                   lda     shotInks,y                                     ; The extra red entry lets the last ink wrap
                        sta     zShotInk                                       ; All four pixels start with the same colour
                        ldy     zShotRun                                       ; Return to the width word
                        bra     dbPair                                         ; Read the first pair just past it
dbOut                   rts

; Read each run and look one pair ahead to spot the tip. It starts white
; and fades through grey to its last shade as the beam disappears.
dbNext                  iny
                        iny
                        iny
                        iny                                                    ; Four bytes per start and end pair
dbPair                  lda     beamRuns+2,y                                   ; First pixel of this run
                        bmi     dbOut                                          ; Minus one marks the end
                        lda     beamRuns+6,y                                   ; Peek at the following start
                        bpl     dbNormal                                       ; Another run follows, keep the beam colour
                        lda     #$1111                                         ; Last pair, make the tip white
                        ldx     zShotStep                                      ; Which of the nine poses is this?
                        cpx     #14                                            ; Has the eighth pose started?
                        bcc     dbTip                                          ; Keep white up to that point
                        lda     #$9999                                         ; First step of the fade
                        cpx     #16                                            ; Is this the ninth and last pose?
                        bcc     dbTip
                        lda     #$CCCC                                         ; Use the last tip colour
dbTip                   sta     zShotInk                                       ; Only the tip is left to draw
dbNormal                lda     zShotDX                                        ; Is this a leftward beam?
                        bmi     dbMirror                                       ; Mirror each run around the tail
                        lda     zShotOrigin                                    ; For rightward fire add the start
                        clc
                        adc     beamRuns+2,y                                   ; First pixel in this span
                        sta     zTemp00                                        ; Remember it while finding the other end
                        lda     zShotOrigin
                        clc
                        adc     beamRuns+4,y                                   ; Add the exclusive end to the same tail
                        cmp     #SCREENW                                       ; Clip at the right edge
                        bcc     dbWithin
                        lda     #SCREENW                                       ; Keep the end just past pixel 319
dbWithin                sta     zTemp01                                        ; Save the end for queueRun
                        lda     zTemp00                                        ; Recover the first pixel
                        cmp     #SCREENW                                       ; Has the whole run gone off to the right?
                        bcs     dbOut                                          ; Later runs will be offscreen too
                        bra     dbSpan
dbMirror                lda     zShotOrigin                                    ; For leftward fire subtract the offsets
                        sec
                        sbc     beamRuns+2,y                                   ; The smaller offset gives the right edge
                        beq     dbOut                                          ; Nothing left if the end is zero
                        bmi     dbOut                                          ; Or if it is already negative
                        sta     zTemp01                                        ; Remember the exclusive end
                        lda     zShotOrigin                                    ; Start at the same tail again
                        sec
                        sbc     beamRuns+4,y                                   ; The larger offset gives the left edge
                        bpl     dbSpan                                         ; Already within the screen?
                        lda     #0                                             ; Clip the run at pixel 0
dbSpan                  jsr     queueRun                                       ; Prepare the words for just this lit span
                        bra     dbNext                                         ; Move on to the next pair

; [A, zTemp01) was clipped before dispatch. Align four pixels at a
; time so the word containing pixel 319 stays wholly on this row.
; From left to right the four pixel masks in a screen word are $00F0,
; $000F, $F000 and $0F00. The 65816 puts the low byte first and the IIgs
; displays its high nibble first.
startMask               dc      i2'$FFFF,$FF0F,$FF00,$0F00'                    ; Light from the chosen pixel to the right
endMask                 dc      i2'$00F0,$00FF,$F0FF,$FFFF'                    ; Light up to and including the last pixel
queueRun                phy                                                    ; Keep our place in beamRuns
                        sta     zTemp00                                        ; Save the first pixel of the span
                        and     #3                                             ; Which of the four pixels starts the run?
                        asl     a                                              ; Two bytes per mask
                        tay
                        lda     startMask,y                                    ; Get the first word's allowed pixels
                        sta     zTemp02                                        ; Keep this mask for the first write
                        lda     zTemp00                                        ; Get the first pixel again
                        and     #$FFFC                                         ; Round down to the start of its group of four
                        lsr     a                                              ; Convert the aligned position to bytes
                        clc
                        adc     zShotRow                                       ; Add the start of the scan line
                        sta     zTemp03                                        ; First screen word to paint
                        lda     zTemp01                                        ; The right edge is exclusive
                        dec     a                                              ; Back up to the final lit pixel
                        and     #3                                             ; Find its position in the last word
                        asl     a                                              ; Index the end masks by word
                        tay
                        lda     zTemp01                                        ; Get the exclusive edge again
                        dec     a                                              ; Include the word holding the very last pixel
                        and     #$FFFC                                         ; Align to the start of that word
                        lsr     a                                              ; Convert the pixel position to bytes
                        clc
                        adc     zShotRow                                       ; Add the same row base
                        sta     zTemp04                                        ; Remember where the run finishes
                        ldx     zBeamEnd                                       ; Append to the words from earlier spans
qrLoop                  lda     zTemp03                                        ; Take the current screen position
                        sta     beamAddress,x                                  ; Record it without touching the screen yet
                        cmp     zTemp04                                        ; Are we at the final word?
                        beq     qrLast                                         ; The first and last can be the same word
                        lda     zTemp02                                        ; Use the left mask on the first pass
                        jsr     qrSave                                         ; Save the pixels and the background mask
                        lda     #$FFFF                                         ; Use all four pixels of each middle word
                        sta     zTemp02
                        inc     zTemp03
                        inc     zTemp03                                        ; Advance two bytes across the screen
                        bra     qrLoop
qrLast                  lda     zTemp02                                        ; Begin with whatever the left edge allowed
                        and     endMask,y                                      ; Remove pixels past the right edge
                        jsr     qrSave                                         ; Save this last word as well
                        stx     zBeamEnd                                       ; Remember where the next run can start
                        ply                                                    ; Restore our place in the beam pattern
                        rts
qrSave                  eor     #$FFFF                                         ; Invert the bits that the laser covers
                        sta     beamKeep,x                                     ; Ones now preserve the surrounding pixels
                        eor     #$FFFF                                         ; Recover the laser's own mask
                        and     zShotInk                                       ; Limit its colour to those pixels
                        sta     beamInk,x                                      ; Save the bits to add at drawing time
                        inx
                        inx                                                    ; Advance one entry in all three lists
                        rts

; The beam has now passed the whole group. Read each screen word as it
; stands after the earlier layers were drawn. Several runs can share a
; word, so keep the pixels written by earlier runs too.
drawShots               entry
                        ldy     #0                                             ; Start at the first prepared word
                        cpy     zBeamEnd                                       ; Is there any laser left on screen?
                        beq     dwDone                                         ; Nothing to draw
dwNext                  ldx     beamAddress,y                                  ; Get the destination within the screen bank
                        lda     SCREEN_ROW_BASE,x                              ; Read the four pixels already there
                        and     beamKeep,y                                     ; Clear just the laser pixels
                        ora     beamInk,y                                      ; Put the chosen colour in the holes
                        sta     SCREEN_ROW_BASE,x                              ; Write back the complete word
                        iny
                        iny                                                    ; Advance two bytes in the prepared lists
                        cpy     zBeamEnd                                       ; Have we drawn every queued run?
                        bcc     dwNext                                         ; Continue through the remaining words
                        ldx     #SHOT_END-2                                    ; Now hand the erase list to the next frame
dwSave                  lda     nextAddress,x                                  ; Take the new address for each shot
                        sta     shotAddress,x                                  ; Replace the old address only after painting
                        lda     nextLength,x                                   ; Get the clipped length in bytes
                        sta     shotLength,x                                   ; Keep it beside the start address
                        dex
                        dex
                        bpl     dwSave                                         ; Repeat for all six slots
dwDone                  rts

                        END
