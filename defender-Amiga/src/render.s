; Single 4-plane OCS playfield. Rendering consumes immutable command
; records so a slow frame can be omitted without altering game state.
        section code,code

; Start each tick by rewinding the write pointers. No need to erase the
; arrays. Only records between the base and the next pointer get painted.
draw_reset:
        move.l  #poses,nextPose         ; Sprite poses and centres
        move.l  #dots,nextDot           ; Points and horizontal strokes
        move.l  #labels,nextGlyph       ; One entry per visible letter
        move.l  #marks,nextMark         ; Positions on the scanner
        clr.w   flash                   ; Restore black unless a bomb flashes
        rts

queue_full:
        move.w  #1,drawOverflow         ; Latch the error without writing past the array
        rts

; D0 is a signed ID, D1 the frame and D2,D3 its logical centre. The converter
; builds a second set of entries for mirrored images. For example -1 AND 63
; gives 63, the left-facing ship.
sprite:
        move.l  nextPose,a0             ; First free pose
        cmpa.l  #posesEnd,a0            ; Beyond the final slot?
        bhs     queue_full              ; Protect the next array
        andi.w  #63,d0                  ; Fold negative IDs into the mirror entries
        lsl.w   #2,d0                   ; Four bytes per pointer
        lea     artTable,a1             ; List of animations
        move.l  (a1,d0.w),a1            ; Find this shape's frames
        move.l  a1,d0                   ; MOVEA leaves flags alone, so test via D0
        beq     queue_full              ; Reject an empty entry
        lsl.w   #2,d1                   ; Scale the frame number too
        move.l  (a1,d1.w),(a0)+         ; Save the frame descriptor pointer
        move.w  d2,(a0)+                ; Centre X
        move.w  d3,(a0)+                ; Centre Y
        move.l  a0,nextPose             ; Publish the complete pose
        rts

; A point is a line of width one. Fall through with D0,D1 as position and D2
; as ink. Other callers supply D3 and enter at stripe.
plot:
        moveq   #1,d3                   ; One logical unit
stripe:
        tst.w   d3                      ; Check the width
        ble     .out                    ; Skip an empty stroke
        move.l  nextDot,a0              ; First free record
        cmpa.l  #dotsEnd,a0             ; Compare with the limit
        bhs     queue_full              ; Avoid spilling into the next array
        move.w  d0,(a0)+                ; Starting X
        move.w  d1,(a0)+                ; Height above the bottom
        move.w  d2,(a0)+                ; Palette index
        move.w  d3,(a0)+                ; Width
        move.l  a0,nextDot              ; Advance after writing all four words
.out:
        rts

thick_stripe:
        bsr     stripe                  ; Draw the upper stroke
        subq.w  #3,d1                   ; Drop three units, about one raster line
        bra     stripe                  ; Return through the lower stroke

; N letters have N-1 gaps between their centres. Deduct one advance for every
; letter from VIEW_W + 17, then halve what remains. A single letter lands at X
; 384.
centered:
        move.l  a0,a1                   ; Scan a copy of the string pointer
        move.w  #VIEW_W+17,d0           ; Include one extra gap
.count:
        tst.b   (a1)+                   ; Test the next character
        beq     .center                 ; Stop at the terminator
        subi.w  #17,d0                  ; Allow for this letter or space
        bra     .count                  ; Keep counting
.center:
        asr.w   #1,d0                   ; Signed half gives the first centre X

; Read a zero-terminated string from A0. D0,D1 give the first centre and D2
; the colour. Store a font offset now and choose the alignment when we know
; the exact pixel location.
text:
        move.l  nextGlyph,a1            ; Next letter slot
.char:
        moveq   #0,d3                   ; Prepare an unsigned byte
        move.b  (a0)+,d3                ; Read a character
        beq     .end                    ; End at zero
        cmpi.b  #' ',d3                 ; Is it a space?
        beq     .space                  ; Advance without consuming a record
        cmpa.l  #labelsEnd,a1           ; Check for a free slot
        bhs     queue_full              ; Protect the queue boundary
        andi.w  #127,d3                 ; Use the seven-bit character code
        lsl.w   #3,d3                   ; Eight source bytes per glyph
        move.w  d3,(a1)+                ; Font offset
        move.w  d0,(a1)+                ; Centre X
        move.w  d1,(a1)+                ; Centre Y
        move.w  d2,(a1)+                ; Text ink
.space:
        addi.w  #17,d0                  ; Advance along the baseline
        bra     .char                   ; Try another letter
.end:
        move.l  a1,nextGlyph            ; Save the new end of the queue
        rts

; The blitter can write to memory while the 68000 runs the game. Before
; we give it another job, check that it has finished the previous one.
; A6 points at the custom chips. DMACONR at offset 2 reports their status.
wait_blit:
        tst.w   2(a6)                   ; On early Agnus the busy flag can take a read to appear
.wait:
        btst    #6,2(a6)                ; Test bit 6 of the high byte, bit 14 of DMACONR
        bne     .wait                   ; A set bit means the blitter is still working
        rts

; How can an 800-row clear fit a 200-line screen?
;
; Each pixel gets one bit from each of four planes. We keep the four
; rows for line 0 together, then the four for line 1, and so on. The
; blitter can walk all 200 x 4 rows in order with a single command.
;
; One row of one plane occupies 48 bytes in memory.
;
;     4 hidden  |  40 visible (320 bits)  |  4 hidden
;               ^ canvas starts here on the first row
;
; From the end of the visible part, skip the four bytes on the right
; and the next row's four on the left. The blitter calls that skip
; the destination modulo. It counts bytes even though width counts words.
;
; Write BLTSIZE last. That write starts the job. Its low six bits
; hold the width, so multiply the height by 64 to move it above them.
clear_screen:
        bsr     wait_blit               ; Now we can safely change the blitter registers
        move.l  #$01000000,$40(a6)      ; BLTCON0 enables only destination D and writes zeros
                                        ; The low word also clears BLTCON1 for a forward pass
        move.w  #PLANE-40,$66(a6)       ; BLTDMOD skips the 8 hidden bytes between writes
        move.l  canvas,$54(a6)          ; BLTDPT points at the first visible word
        move.w  #800*64+20,$58(a6)      ; Start 800 rows of 20 words each (40 bytes)
        rts                             ; The 68000 can start the next tick while the clear runs

; Copy the last complete picture into a fresh canvas. The beam can keep
; reading the original while we add the pause message to the copy.
pause_picture:
        bsr     draw_reset              ; Discard all but the new message
        bsr     wait_blit               ; Let the previous clear finish
        move.l  frontCanvas,d0          ; Copy the last submitted picture
.copy:
        move.l  #$09f00000,$40(a6)      ; Enable A and D and copy A unchanged
        move.l  #-1,$44(a6)             ; Pass every bit in the end words
        move.l  d0,$50(a6)              ; BLTAPT reads the front buffer
        move.l  canvas,$54(a6)          ; BLTDPT writes to the drawing surface
        move.w  #PLANE-40,$64(a6)       ; BLTAMOD skips source margins
        move.w  #PLANE-40,$66(a6)       ; BLTDMOD skips destination margins
        move.w  #800*64+20,$58(a6)      ; Start the same 800 by 20 walk as clear_screen
        lea     .pause,a0               ; Build the message during the copy
        move.w  #240,d1                 ; Half the logical height
        moveq   #COL_YELLOW,d2          ; Yellow on black
        bsr     centered                ; Queue the letters
        bsr     wait_blit               ; Wait before touching the copy
        move.l  canvas,a0               ; Start at the visible origin
        ; Cover even the wider PLAYER ONE title during its fade.
        adda.w  #93*STRIDE+14,a0        ; Row 93, fourteen bytes or 112 pixels from the left
        moveq   #14*4-1,d0              ; Four planes for each of fourteen lines
.erase:
        clr.l   (a0)                    ; Clear the first 32 pixels
        clr.l   4(a0)                   ; Then the middle 32
        clr.l   8(a0)                   ; Finish a 96-pixel patch
        lea     PLANE(a0),a0            ; Next plane row
        dbra    d0,.erase               ; Cover all 56 rows
        bra     print_labels            ; Add the pause text
.pause: dc.b "PAUSED",0
        even

render:
        tst.w   hud                     ; Does this page have scenery?
        beq     .noHUD                  ; Skip it on plain pages
        jsr     draw_background         ; Terrain, stars and instruments first
.noHUD:
        bsr     wait_blit               ; Wait before writing with the CPU
        bsr     paint_dots              ; Lay down beams and dots
        jsr     paint_particles         ; Paint bursts and fragments
        bsr     paint_sprites           ; Composite masked artwork
        bsr     wait_blit               ; Let the last blit finish
        bra     print_labels            ; Text goes on top

; Each frame descriptor starts with four words for width, height and pivot
; X,Y, then two longs pointing at the mask and artwork. The blitter combines
; three sources into destination D. Where mask A is one choose artwork B,
; elsewhere keep the previous screen C.
; The blitter calls this operation $ca. For each bit it computes
; D = (A AND B) OR ((NOT A) AND C). Zeroing the last mask word before
; shifting lets only the previous word's spill reach the screen.
; Clipping at left and right happens in the two hidden guard words.
paint_sprites:
        lea     poses,a5                ; Visit poses in submission order
        lea     projection,a4           ; Logical to physical coordinate table
        move.l  canvas,a3               ; Visible origin of the destination
        move.l  nextPose,d7             ; Stop at the saved write pointer
        ; The preceding blit has completed. The source strides and
        ; word masks are shared by the entire batch, including clips.
        move.l  #$ffff0000,$44(a6)      ; Pass the first mask word and zero the last
        move.l  #$fffefffe,$62(a6)      ; B and A modulos of -2 undo the extra word read
.next:
        cmpa.l  d7,a5                   ; Any poses left?
        bhs     .end                    ; Last blit can still be running
        move.l  (a5)+,a2                ; Address the frame descriptor
        move.w  (a5)+,d0                ; Read centre X
        move.w  (a5)+,d1                ; And centre Y
        cmpi.w  #-64,d0                 ; Check the projection table's padding
        blt     .next                   ; Too far left
        cmpi.w  #832,d0                 ; Allow 64 extra units on the right
        bge     .next                   ; Outside the table
        cmpi.w  #-64,d1                 ; Check Y below the screen
        blt     .next
        cmpi.w  #544,d1                 ; Allow the same margin above 480
        bge     .next
        add.w   d0,d0                   ; Word index for X
        add.w   d1,d1                   ; And for Y
        move.w  (a4,d0.w),d0            ; Project the centre into pixels
        sub.w   4(a2),d0                ; Subtract pivot X to find the left edge
        move.w  #200,d2                 ; Screen rows count downwards
        sub.w   (a4,d1.w),d2            ; Invert the game's upward axis
        sub.w   6(a2),d2                ; Subtract pivot Y to find the top
        cmpi.w  #320,d0                 ; Does it start off the right side?
        bge     .next
        cmpi.w  #-32,d0                 ; Two guard words protect the left side
        blt     .next                   ; Too far left to write safely
        cmpi.w  #200,d2                 ; Check the top against the last row
        bge     .next                   ; Wholly below the picture
        move.w  (a2),d4                 ; Read the pixel width
        move.w  d4,d1                   ; Retain it for the word count
        add.w   d0,d1                   ; Compute the exclusive right edge
        ble     .next                   ; Nothing reaches column zero
        ; Even the far rightmost column has room for a two-word
        ; graphic plus its spill. Larger title graphics stay centred.
        cmpi.w  #32,d4                  ; Ordinary sprite up to two words wide?
        bls     .width                  ; These fit the guarded row
        cmpi.w  #336,d1                 ; Check the wider images separately
        bgt     .next                   ; Reject an unsafe title placement
.width:
        addi.w  #15,d4                  ; Round the source width upwards
        lsr.w   #4,d4                   ; Count 16-pixel words
        move.w  2(a2),d5                ; Original height in lines
        move.l  8(a2),a0                ; A reads the mask
        move.l  12(a2),a1               ; B reads the colours
        tst.w   d2                      ; Is the first row above the screen?
        bpl     .bottom                 ; Nonnegative Y needs only a bottom check
        add.w   d2,d5                   ; Negative Y reduces the visible height
        ble     .next                   ; Nothing remains on screen
        neg.w   d2                      ; Count the missing lines
        mulu    d4,d2                   ; Multiply by words per plane row
        lsl.w   #3,d2                   ; Four planes times two bytes per word
        adda.w  d2,a0                   ; Skip those mask bytes
        adda.w  d2,a1                   ; Skip the corresponding image bytes
        moveq   #0,d2                   ; Begin at the first visible line
.bottom:
        move.w  #200,d1                 ; Start with full screen height
        sub.w   d2,d1                   ; Rows still available from Y
        cmp.w   d1,d5                   ; Does the whole image fit?
        bls     .ok                     ; Keep the requested height
        move.w  d1,d5                   ; Clip at the bottom
.ok:
        mulu    #STRIDE,d2              ; Row number to byte offset
        lea     (a3,d2.l),a2            ; Long index since this can exceed 32767
        move.w  d0,d1                   ; Keep X for the fine shift

; At X = -1 the arithmetic shift gives word -1 while the low nibble gives
; shift 15. The first pixel then lands just outside the visible area.
        asr.w   #4,d1                   ; Divide signed X by 16, rounding down
        add.w   d1,d1                   ; Two bytes per word
        adda.w  d1,a2                   ; Locate the first destination word
        andi.w  #15,d0                  ; Offset inside that word
        ror.w   #4,d0                   ; Rotate it into bits 15 through 12
        move.w  d0,d1                   ; Shift B by the same amount as A
        ori.w   #$0fca,d0               ; Enable ABCD with the $ca mask operation
        addq.w  #1,d4                   ; Allow a final word for spill
        lsl.w   #8,d5                   ; Four plane rows per line times 64 for BLTSIZE
        or.w    d4,d5                   ; Pack width into the six low bits
        add.w   d4,d4                   ; Count bytes written per row
        moveq   #PLANE,d2               ; Distance to the next plane
        sub.w   d4,d2                   ; Skip whatever the blit did not touch
        bsr     wait_blit               ; Now we need the previous job's registers
        move.w  d0,$40(a6)              ; BLTCON0 sets logic and mask shift
        move.w  d1,$42(a6)              ; BLTCON1 sets image shift
        move.l  a2,$48(a6)              ; BLTCPT reads the old screen
        move.l  a1,$4c(a6)              ; BLTBPT reads artwork
        move.l  a0,$50(a6)              ; BLTAPT reads the mask
        move.l  a2,$54(a6)              ; BLTDPT writes back to the same screen words
        move.w  d2,$60(a6)              ; BLTCMOD advances screen reads
        move.w  d2,$66(a6)              ; BLTDMOD applies the same skip on writes
        move.w  d5,$58(a6)              ; BLTSIZE starts the job
        bra     .next                   ; Prepare another pose during this blit
.end:
        rts

; A span covers one or more words. Work in masks at both endpoints,
; doing an exact colour replacement even over terrain and other beams.
paint_dots:
        lea     dots,a5                 ; Begin with the first line record
        lea     projection,a4           ; Use the sprite projection scale
        move.w  #480,d7                 ; Allow the whole view
        tst.w   vitals                  ; Are player instruments visible?
        beq     .next                   ; No score area to protect
        move.w  #402,d7                 ; Use the flight ceiling
.next:
        cmpa.l  nextDot,a5              ; Reached the end of the queue?
        bhs     .out
        movem.w (a5)+,d0-d3             ; Load X, Y, ink and width
        cmp.w   d7,d1                   ; Unsigned test catches negative Y too
        bhs     .next                   ; Outside the field
        cmpi.w  #768,d0                 ; Check the start
        bge     .next                   ; Wholly to the right
        add.w   d0,d3                   ; Form the exclusive end
        ble     .next                   ; Wholly to the left
        tst.w   d0                      ; Start outside the view?
        bpl     .left                   ; Already inside
        moveq   #0,d0                   ; Clip the start
.left:
        cmpi.w  #768,d3                 ; Test the far edge
        bls     .right                  ; Exactly 768 is allowed
        move.w  #768,d3                 ; Clip the end
.right:
        add.w   d0,d0                   ; Word offset for X
        add.w   d1,d1                   ; For Y
        add.w   d3,d3                   ; And for the end
        move.w  (a4,d0.w),d0            ; Project the start and end separately
        move.w  (a4,d3.w),d3            ; Adjacent strokes then meet at the same pixel
        move.w  #199,d4                 ; Last physical line
        sub.w   (a4,d1.w),d4            ; Count upwards from the bottom
        sub.w   d0,d3                   ; Recover width in pixels
        bgt     .span                   ; Does it cover at least one pixel?
        moveq   #1,d3                   ; Keep a tiny spark visible after rounding
.span:
        move.w  d4,d1                   ; Pass the row in D1
        bsr     pixel_span              ; Replace just these pixels
        bra     .next                   ; Continue through the queue
.out:
        rts

; To draw three pixels at offset 2, shift $ffff right twice for $3fff.
; Intersect it with $ffff shifted left eleven times and we get $3800. OR sets
; the three pixels. AND with the inverse clears them.
; Physical coordinates. d0=x d1=y d2=ink d3=width, all in bounds.
; Clobbers d0-d6 and a0. Caller preserves d7, a1-a5.
pixel_span:
        mulu    #STRIDE,d1              ; Offset to the desired line
        move.l  canvas,a0               ; Start at the visible origin
        adda.l  d1,a0                   ; Select that line
        move.w  d0,d1                   ; Keep X for the bit offset
        lsr.w   #4,d1                   ; Find the word containing X
        add.w   d1,d1                   ; Two bytes per word
        adda.w  d1,a0                   ; Address it in plane zero
        andi.w  #15,d0                  ; Start within the word
        moveq   #-1,d4                  ; Begin with all pixels selected
        lsr.w   d0,d4                   ; Protect pixels to the left
        add.w   d0,d3                   ; End relative to the start of this word
.word:
        moveq   #16,d5                  ; Room in one word
        sub.w   d3,d5                   ; Unused pixels on the right
        ble     .ink                    ; No right cut if we reach the edge
        moveq   #-1,d6                  ; Prepare the end mask
        lsl.w   d5,d6                   ; Zeros beyond the last pixel
        and.w   d6,d4                   ; Keep only pixels inside both limits
.ink:
        move.w  d4,d6                   ; Copy the drawing mask
        not.w   d6                      ; Protect everything outside the stroke
        btst    #0,d2                   ; Test the low ink bit
        beq     .c0                     ; A zero requires erasing old colour
        or.w    d4,(a0)                 ; Set the selected bits
        bra     .p1
.c0:    and.w   d6,(a0)                 ; Clear them instead
.p1:
        btst    #1,d2                   ; Second ink bit
        beq     .c1
        or.w    d4,PLANE(a0)            ; Set in plane one
        bra     .p2
.c1:    and.w   d6,PLANE(a0)            ; Clear in plane one
.p2:
        btst    #2,d2                   ; Third ink bit
        beq     .c2
        or.w    d4,2*PLANE(a0)          ; Set in plane two
        bra     .p3
.c2:    and.w   d6,2*PLANE(a0)          ; Clear in plane two
.p3:
        btst    #3,d2                   ; Top ink bit
        beq     .c3
        or.w    d4,3*PLANE(a0)          ; Set in plane three
        bra     .done
.c3:    and.w   d6,3*PLANE(a0)          ; Clear in plane three
.done:
        addq.l  #2,a0                   ; Next word on this line
        moveq   #-1,d4                  ; Only the first word needs a left cut
        subi.w  #16,d3                  ; Move the endpoint back one word
        bgt     .word                   ; Continue if more pixels remain
        rts

; Cache the 16 bit alignments of each 7x7 character in ordinary RAM.
; A single longword then covers both words even across a word boundary.
init_font:
        lea     fontShifts,a0           ; Destination of all alignments
        moveq   #8,d1                   ; Rotate by eight to place the byte at the top
.phase:
        lea     fontBits+32*8,a1        ; Start at ASCII space
        move.w  #64*8-1,d2              ; 64 letters times eight rows
.byte:
        moveq   #0,d0                   ; Clear the other 24 bits
        move.b  (a1)+,d0                ; Take one source row
        ror.l   d1,d0                   ; Rotate up to its position across two words
        move.l  d0,(a0)+                ; Store both words together
        dbra    d2,.byte                ; Finish the alphabet at this alignment
        addq.w  #1,d1                   ; Shift right one more pixel
        cmpi.w  #24,d1                  ; Counts 8 through 23 give 16 alignments
        blo     .phase                  ; Read the same alphabet again
        rts

; Replace the ink exactly, even over the ridge or another moving actor.
; Select the plane operations once per letter.

; VASM expands this macro once per ink. IFNE tests the colour bits at assembly
; time, so no runtime colour tests are needed inside a letter. Each expansion
; draws seven rows.
glyph macro                             ; Generate the full replacement path
glyphRow set 0                          ; First row starts at offset zero
        rept 7                          ; Unroll the seven visible rows
        move.l  (a1)+,d0                ; Load aligned strokes
        move.l  d0,d4                   ; Make the corresponding eraser
        not.l   d4                      ; Zero bits now mark the strokes
        ifne (\1)&1                     ; Does this ink use plane zero?
        or.l    d0,glyphRow(a0)         ; Set strokes in the first plane
        else
        and.l   d4,glyphRow(a0)         ; Otherwise clear them
        endc
        ifne (\1)&2                     ; Choose the operation for plane one
        or.l    d0,glyphRow+PLANE(a0)   ; Set the next plane
        else
        and.l   d4,glyphRow+PLANE(a0)   ; Or remove its old colour
        endc
        ifne (\1)&4                     ; Check ink bit two
        or.l    d0,glyphRow+2*PLANE(a0)  ; Set plane two
        else
        and.l   d4,glyphRow+2*PLANE(a0)  ; Or clear it
        endc
        and.l   d4,glyphRow+3*PLANE(a0)  ; Text colours 0 through 7 never use plane three
glyphRow set glyphRow+STRIDE            ; Next physical line at the same X
        endr
        bra     .next                   ; Return to the loop over letters
        endm

; The credit lines, Hall and key menus have a clear background. Only
; touch the active planes there, avoiding thousands of Chip RAM writes.
plainGlyph macro
glyphRow set 0                          ; Start at the first line
        rept 7                          ; Emit all seven rows
        move.l  (a1)+,d0                ; Fetch the pre-shifted ink mask
        ifne (\1)&1                     ; Emit a write only for a set bit
        or.l    d0,glyphRow(a0)         ; Apply plane zero
        endc
        ifne (\1)&2                     ; Check the next bit
        or.l    d0,glyphRow+PLANE(a0)   ; Apply plane one
        endc
        ifne (\1)&4                     ; Check the highest text bit
        or.l    d0,glyphRow+2*PLANE(a0)  ; Apply plane two
        endc
glyphRow set glyphRow+STRIDE            ; Move down one line
        endr
        bra     .next                   ; Continue to the next letter
        endm

; Choose the shorter plain drawing routines only on a clean background. Moving
; tiles can pass under the letters during the opening, so use the full
; replacement path until the tiles settle.
print_labels:
        lea     labels,a5               ; First queued character
        lea     projection,a4           ; Coordinate lookup
        lea     fontShifts,a3           ; Base of the aligned alphabets
        moveq   #0,d5                   ; Offset zero means full replacement
        tst.w   hud                     ; Is the scenery present?
        bne.s   .next                   ; Always replace ink over scenery
        cmpi.w  #FE_OPENING,fePage      ; Is this the logo page?
        bne.s   .plain                  ; Other plain screens can use the faster path
        cmpi.l  #logoFlightEnd,feFlight  ; Have all the logo pieces arrived?
        bne.s   .next                   ; Keep full replacement during flight
.plain:
        moveq   #16,d5                  ; Skip eight word entries in the dispatch table
.next:
        cmpa.l  nextGlyph,a5            ; Any letters left?
        bhs     .out
        movem.w (a5)+,d0-d3             ; Read font offset, X, Y and ink
        cmpi.w  #768,d1                 ; Check X as unsigned
        bhs     .next                   ; Skip centres beyond the visible range
        subi.w  #8,d2                   ; Move to the lower edge of the letter
        cmpi.w  #465,d2                 ; Require space for the full height
        bhs     .next                   ; Also catches negative values
        subi.w  #32*8,d0                ; Drop codes before space
        andi.w  #63*8,d0                ; Select a cached letter
        lsl.w   #2,d0                   ; Each row byte became a long
        lea     (a3,d0.w),a1            ; Start with the unshifted version
        add.w   d1,d1                   ; Word index into projection
        move.w  (a4,d1.w),d1            ; Centre in pixels
        subq.w  #3,d1                   ; Back up to the first of seven columns
        add.w   d2,d2                   ; Project Y using the same table
        move.w  #193,d0                 ; Last possible top row of a seven-line glyph
        sub.w   (a4,d2.w),d0            ; Invert Y to get the first screen line
        mulu    #STRIDE,d0              ; Convert to bytes
        move.l  canvas,a0               ; Start at the drawing surface
        adda.l  d0,a0                   ; Select the line
        move.w  d1,d2                   ; Keep X for alignment
        asr.w   #4,d2                   ; Find the containing word, even at the left margin
        add.w   d2,d2                   ; Scale to bytes
        adda.w  d2,a0                   ; Destination for the first pair of words
        andi.w  #15,d1                  ; Offset inside this word
        ror.w   #5,d1                   ; Rotate the nibble up to multiply by 2048
        adda.w  d1,a1                   ; Each alphabet occupies 64 times 8 times 4 bytes
        andi.w  #7,d3                   ; Use the eight text colours
        add.w   d3,d3                   ; Two bytes per relative jump
        add.w   d5,d3                   ; Full or plain set of entries
        move.w  .inks(pc,d3.w),d3       ; Read the displacement from the table
        jmp     .inks(pc,d3.w)          ; Jump relative to that same base
.out:
        rts
.inks:
        dc.w    .black-.inks,.red-.inks,.yellow-.inks,.green-.inks  ; Replace inks 0 through 3
        dc.w    .cyan-.inks,.blue-.inks,.purple-.inks,.white-.inks  ; Replace inks 4 through 7
        dc.w    .next-.inks,.r-.inks,.y-.inks,.g-.inks  ; Black on a clear screen can skip the letter
        dc.w    .c-.inks,.b-.inks,.p-.inks,.w-.inks  ; Remaining plain colours
.r:     plainGlyph 1                    ; Set only plane zero
.y:     plainGlyph 2                    ; Set plane one
.g:     plainGlyph 3                    ; Set planes zero and one
.c:     plainGlyph 4                    ; Set plane two
.b:     plainGlyph 5                    ; Set planes zero and two
.p:     plainGlyph 6                    ; Set planes one and two
.w:     plainGlyph 7                    ; Set all three low planes
.black: glyph 0                         ; Erase the strokes on all planes
.red:   glyph 1                         ; The full forms also clear unused planes
.yellow: glyph 2
.green: glyph 3
.cyan:  glyph 4
.blue:  glyph 5
.purple: glyph 6
.white: glyph 7

        section vars,bss
fontShifts: ds.l 16*64*8                ; One long per row and alignment
drawOverflow: ds.w 1                    ; Latch any failed queue insertion
nextPose: ds.l 1                        ; End of sprite records
nextDot: ds.l 1                         ; End of line records
nextGlyph: ds.l 1                       ; End of letter records
nextMark: ds.l 1                        ; End of scanner records
poses:  ds.b 512*8                      ; Frame pointer and centre
posesEnd:
dots:   ds.b 4096*8                     ; Four words per stroke
dotsEnd:
labels: ds.b 512*8                      ; Four words per character
labelsEnd:
marks:  ds.b 260*6                      ; Three words per scanner mark
marksEnd:
