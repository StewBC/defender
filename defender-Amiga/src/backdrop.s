; Keep the world in logical units. The main view shows 768 units in 320
; pixels, the scanner all 6144 in just 160. A scanner pixel therefore covers
; sixteen times as much ground as a screen pixel.
        section code,code
; Linked strips in increasing X, stable at equal X. Each strip is 48
; logical units wide, so a moving window visits at most 17 of 128 lists.
; A star stores x, y, visibility, decay, two inks, row offset and next.
init_stars:
        movem.l d5/d7/a2,-(sp)
        ; A lookup replaces a multiply and divide for every scanner dot.
        ; Each entry is 4 * floor(5*x/192), an offset into mapColumns.
        lea     mapIndex,a0             ; One word per whole world X
        moveq   #0,d0                   ; Start at scanner column zero
        moveq   #0,d1                   ; No fractional column yet
        move.w  #WORLD_W-1,d2           ; Cover all 6144 positions
.index:
        move.w  d0,(a0)+                ; Save the current column's byte offset
        addq.w  #5,d1                   ; Each unit advances 5/192 of a column
        cmpi.w  #192,d1                 ; Reached the next whole column?
        blo.s   .step                   ; Otherwise retain the same offset
        subi.w  #192,d1                 ; Keep the fractional excess
        addq.w  #4,d0                   ; Each column record uses four bytes
.step:
        dbra    d2,.index               ; Fill the projection lookup
        lea     starHeads,a0            ; One head pointer per strip
        moveq   #127,d0                 ; 6144 divided by 48 gives 128 strips
.clear:
        clr.l   (a0)+                   ; Null means an empty chain
        dbra    d0,.clear               ; Clear all heads before linking
        lea     stars,a2                ; First 16-byte star record
        move.w  #199,d7                 ; Place 200 stars
.loop:
        moveq   #2,d0                   ; Two possible sizes
        jsr     random_visual           ; Consume the same random choice as the original
        ; Retain the size draw in the RNG stream. Both 2 and 3 units
        ; round to one physical pixel at this resolution.
        move.w  #WORLD_W,d0             ; Pick a horizontal position anywhere
        jsr     random_visual           ; Use the visual sequence throughout
        move.w  d0,(a2)                 ; Store whole world X
        move.w  #FIELD_H,d0             ; Limit height to the field
        jsr     random_visual           ; Choose the star's height
        move.w  d0,2(a2)                ; Store whole Y
        moveq   #2,d0                   ; Two possible initial states
        jsr     random_visual
        move.w  d0,4(a2)                ; Zero starts invisible
        move.w  #128,d0                 ; Choose one of 128 delays
        jsr     random_visual
        addi.w  #30,d0                  ; At least thirty ticks
        move.w  d0,6(a2)                ; Store time left in this phase
        moveq   #2,d0                   ; Two inks alternate as the star twinkles
        jsr     random_visual           ; Choose which byte to fill first
        move.w  d0,d5                   ; Byte offset zero or one
        moveq   #9,d0                   ; Nine candidate values
        jsr     random_visual           ; Pick the first
        bsr     star_color              ; Map the roll to a star ink
        move.b  d0,8(a2,d5.w)           ; Store one byte of the colour pair
        eori.w  #1,d5                   ; Switch byte positions
        moveq   #9,d0                   ; Same range for the second colour
        jsr     random_visual
        bsr     star_color              ; Apply the same colour rule
        move.b  d0,8(a2,d5.w)           ; Fill the remaining byte
        move.w  2(a2),d0                ; Height never changes, so project it now
        add.w   d0,d0                   ; Two bytes per projection entry
        lea     projection,a0           ; Locate the scale table
        move.w  #167,d1                 ; Last row relative to screen line 32
        sub.w   (a0,d0.w),d1            ; Turn upward Y into downward rows
        mulu    #STRIDE,d1              ; Convert to an offset from line 32
        move.w  d1,10(a2)               ; Save that distance in bytes
        moveq   #0,d0                   ; Prepare an unsigned dividend
        move.w  (a2),d0                 ; Read world X
        divu    #48,d0                  ; Quotient selects the 48-unit strip
        lsl.w   #2,d0                   ; Four bytes per head pointer

; A0 points to a link we can rewrite. At first it is the list head. Later it
; can be the next field inside a star. This lets the same two stores insert at
; the front, middle or end.
        lea     starHeads,a0            ; Base of the strip directory
        adda.w  d0,a0                   ; Find the head for this X
.search:
        move.l  (a0),d0                 ; Read the next star pointer
        beq.s   .insert                 ; Null means append here
        movea.l d0,a1                   ; Inspect that star
        move.w  (a1),d1                 ; Existing X
        cmp.w   (a2),d1                 ; Compare with the newcomer
        bhi.s   .insert                 ; Insert before a strictly greater X
        lea     12(a1),a0               ; For an equal X, follow the existing star
        bra.s   .search                 ; Keep searching in order
.insert:
        move.l  d0,12(a2)               ; New star inherits the rest of the chain
        move.l  a2,(a0)                 ; The incoming link now visits it first
        lea     16(a2),a2               ; Advance to the next unused record
        dbra    d7,.loop                ; Repeat until all stars are linked
        movem.l (sp)+,d5/d7/a2
        rts

; Rolls 0 through 5 become 1 through 6. Roll 6 becomes another 1, while 7 and
; 8 pass through.
star_color:
        cmpi.w  #6,d0                   ; Compare the roll with six
        bhi     .out                    ; Keep seven and eight
        bne     .plus                   ; Lower rolls only need the increment
        moveq   #0,d0                   ; Six starts back at zero
.plus:  addq.w  #1,d0                   ; Do not return ink zero
.out:   rts

; Centre the scanner on the view. The view centre is camera + 384. Half a
; world to its left is camera + 384 - 3072, or camera - 2688. This keeps the
; brackets fixed while the ridge moves under them.
background_tick:
        movem.l d4-d5/d7/a2-a4,-(sp)
        tst.w   hud                     ; Is a world being shown?
        beq     .out                    ; Skip the sky on plain pages
        move.w  camera,d0               ; Use the integer camera position
        subi.w  #2688,d0                ; Move back to the scanner's left edge
        bpl     .origin                 ; Already inside the world
        addi.w  #WORLD_W,d0             ; Wrap a negative origin
.origin:
        move.w  d0,origin               ; Save for ridge and markers alike
        lea     seen,a3                 ; Collect stars into a compact list
        moveq   #0,d5                   ; Clear the upper half before DIVU
        move.w  camera,d5               ; Left edge of the flight view
        move.l  d5,d0                   ; Keep the original X handy
        divu    #48,d0                  ; Find the first strip
        lsl.w   #2,d0                   ; Convert to a pointer offset
        lea     starHeads,a4            ; Start at the strip directory
        adda.w  d0,a4                   ; Select that first chain
        ; For integer star X, x < camera+768 means x < ceil(camera)+768.
        ; As in the source, age the entire first partial strip.
        tst.w   camera+2                ; Is the edge between whole coordinates?
        beq.s   .whole                  ; An exact integer needs no change
        addq.w  #1,d5                   ; Round up for the exclusive right boundary
.whole:
        moveq   #16,d7                  ; Sixteen full strips plus a partial one
.strip:
        move.l  (a4)+,d0                ; Read a head and advance to the next
        beq.s   .advance                ; Skip empty strips
.star:
        movea.l d0,a2                   ; A2 points at this star
        move.w  (a2),d4                 ; World X
        sub.w   d5,d4                   ; Distance from the rounded left edge
        cmpi.w  #VIEW_W,d4              ; Reached the right boundary?
        bge.s   .collected              ; Sorted order lets us stop here
        subq.w  #1,6(a2)                ; Age this star even in the first partial strip
        bne     .alive                  ; Keep its current state
        moveq   #2,d0                   ; Choose on or off
        jsr     random_visual
        move.w  d0,4(a2)                ; Store the new visibility
        move.w  #128,d0                 ; Reroll the delay
        jsr     random_visual
        addi.w  #30,d0                  ; Range 30 through 157
        move.w  d0,6(a2)                ; Reload the countdown
        move.w  8(a2),d0                ; Fetch both inks together
        ror.w   #8,d0                   ; Rotate one byte to exchange them
        move.w  d0,8(a2)                ; The high byte is now the active ink
.alive:
        tst.w   4(a2)                   ; Is this star lit?
        beq     .next                   ; Dark stars need no drawing
        tst.w   d4                      ; Left of the visible view?
        bmi.s   .next                   ; Aged but outside
        move.w  d4,(a3)+                ; Queue relative X
        move.w  10(a2),(a3)+            ; Precomputed row offset
        move.w  8(a2),(a3)+             ; Both colours fit the last word
.next:
        move.l  12(a2),d0               ; Follow the star link
        bne.s   .star                   ; More stars in this strip?
.advance:
        cmpa.l  #starHeadsEnd,a4        ; Beyond the final head pointer?
        blo.s   .more                   ; Continue normally
        lea     starHeads,a4            ; Wrap the list reader to strip zero
        subi.w  #WORLD_W,d5             ; Keep relative X continuous across the seam
.more:
        dbra    d7,.strip               ; Visit at most seventeen strips
.collected:
        move.l  a3,seenEnd              ; Publish the end of the visible list
        tst.w   vitals                  ; Are live instruments enabled?
        beq     .out                    ; The demo can stop here
        subq.w  #1,blinkTime            ; Count towards the next score change
        bpl     .tip                    ; Hold the current ink
        move.w  #6,blinkTime            ; Seven samples between changes
        addq.w  #1,scoreInk             ; Next palette entry
        cmpi.w  #7,scoreInk             ; Past white?
        bls     .flash                  ; Use inks one through seven
        move.w  #1,scoreInk             ; Cycle to red
.flash:
        eori.w  #1,scoreHidden          ; Blink the active score
        tst.w   scored                  ; Has this turn produced points?
        beq     .tip                    ; Until then allow the blinking
        clr.w   scoreHidden             ; Keep the score visible after scoring
.tip:
        addq.w  #1,tipInk               ; Advance the bomb nose animation
        cmpi.w  #14,tipInk              ; Seven inks at two ticks apiece
        blo     .ai
        clr.w   tipInk                  ; Restart at red
.ai:
        jsr     ais_scanner             ; Queue the actor blips first
        moveq   #DB_PLAYER,d0           ; Choose the player marker
        move.w  world_x,d2              ; Wrapped ship position
        move.w  player_y,d3             ; Height above the ground
        bsr     mark                    ; Queue last so the pilot is visible over other dots
.out:
        movem.l (sp)+,d4-d5/d7/a2-a4
        rts

; D0 names the object. Store whole world coordinates D2,D3 and the ink,
; postponing projection until the drawing pass. Both the game and the rescue
; demo can add marks this way.
mark:
        cmpi.w  #DB_HUMAN,d0            ; Humans are the last marked type
        bhi     .out                    ; Leave projectiles off the map
        move.l  nextMark,a0             ; Next free marker
        cmpa.l  #marksEnd,a0            ; Check the six-byte record fits
        bhs     queue_full
        move.w  d2,(a0)+                ; World X
        move.w  d3,(a0)+                ; World Y
        lea     mapInk,a1               ; Colour table indexed by object type
        move.b  (a1,d0.w),d1            ; One byte per ID
        cmpi.w  #DB_POD,d0              ; Does this pod need a flashing ink?
        bne     .mutant
        eori.w  #4,podInk               ; Alternate bit two
        move.w  podInk,d2               ; Read the current phase
        eor.w   d2,d1                   ; Toggle that bit of the base colour
        bra     .add                    ; Finish this mark
.mutant:
        cmpi.w  #DB_MUTANT,d0           ; Mutants change colour too
        bne     .add                    ; Keep the table ink for other objects
        move.l  a0,-(sp)                ; Save the write pointer across random_visual
        moveq   #9,d0                   ; Use the star colour range
        jsr     random_visual
        bsr     star_color              ; Map the random result
        move.w  d0,d1                   ; Use this roll as the ink
        move.l  (sp)+,a0                ; Restore the queue pointer
.add:
        andi.w  #15,d1                  ; Keep only four palette bits
        move.w  d1,(a0)+                ; Complete the marker
        move.l  a0,nextMark             ; Publish the new queue boundary
.out:
        rts
mapInk: dc.b 0,7,3,1,3,5,5,1,15,0       ; Player white, lander green, swarmer red, human ink 15

; Text and sprites go into queues for a later pass. The scrolling ridges,
; stars and scanner can be written directly into the cleared canvas now.
draw_background:
        movem.l d4-d7/a2-a5,-(sp)
        tst.w   vitals                  ; Do we need the score panels?
        beq     .terrain                ; Skip them for the demo
        lea     stats,a2                ; First pilot's stats
        moveq   #0,d7                   ; Left panel
        bsr     draw_vitals             ; Queue score and supplies
        cmpi.w  #2,players              ; Second pilot present?
        bne     .terrain
        lea     stats+P_SIZE,a2         ; Second record
        moveq   #1,d7                   ; Right panel
        bsr     draw_vitals             ; Queue matching instruments
.terrain:
        move.l  current,a0              ; Whose planet is on screen?
        tst.w   P_GROUND(a0)            ; Still intact?
        beq     .noLand                 ; No ridge after destruction
        bsr     wait_blit               ; Wait for the screen clear

; The terrain converter writes one plane for the large ridge and another for
; the miniature. Each strip includes enough of the next copy to read through
; the seam without splitting the blit. Round the starting pixel by adding half
; the divisor before division.
        move.w  camera,d0               ; Whole world X of the left edge
        mulu    #5,d0                   ; 320/768 reduces to 5/12
        addq.l  #6,d0                   ; Half the divisor
        divu    #12,d0                  ; Nearest source pixel
        lea     ridgeBits,a0            ; Large ridge in Chip RAM
        move.l  canvas,a1               ; Destination surface
        lea     124*STRIDE+3*PLANE-2(a1),a1  ; Row 124, plane three, one word before the view
        move.w  #362-42,d1              ; 362 source bytes less the 42 fetched
        move.w  #STRIDE-42,d2           ; Advance one screen line after those 42 bytes
        move.w  #60*64+21,d3            ; 60 lines of 20 visible words plus one extra
        bsr     scroll_strip            ; Start copying the mountain strip
        move.w  origin,d0               ; Scanner has its own origin
        mulu    #5,d0                   ; 160/6144 reduces to 5/192
        addi.l  #96,d0                  ; Round to the nearest map column
        divu    #192,d0                 ; Choose the first source column
        lea     mapBits,a0              ; Miniature ridge in Chip RAM
        move.l  canvas,a1               ; Same destination screen
        lea     18*STRIDE+3*PLANE+8(a1),a1  ; Row 18, one word before scanner X 80
        move.w  #42-22,d1               ; 42-byte source pitch minus 22 bytes fetched
        move.w  #STRIDE-22,d2           ; Destination skip between rows
        move.w  #13*64+11,d3            ; Thirteen rows of ten words plus one extra
        bsr     wait_blit               ; Finish the large ridge
        bsr     scroll_strip            ; Start the miniature
        bsr     wait_blit               ; Finish before cleaning its left margin
        moveq   #12,d0                  ; Thirteen leading words to remove
.mask:
        clr.w   (a1)                    ; Erase the spill outside the map
        lea     STRIDE(a1),a1           ; Same plane on the next line
        dbra    d0,.mask                ; Clear the full height
.noLand:
        bsr     wait_blit               ; Also guard the path with no terrain
        tst.w   vitals                  ; Are there supply icons?
        beq.s   .sky
        bsr     draw_tips               ; Paint the flashing bomb noses
.sky:
        lea     projection,a3           ; Scale the collected X coordinates
        lea     seen,a2                 ; Walk the visible stars
        movea.l canvas,a1               ; Start with the canvas
        lea     32*STRIDE(a1),a1        ; Cached row offsets start here
        lea     starBits(pc),a4         ; Sixteen possible single-pixel masks
.stars:
        cmpa.l  seenEnd,a2              ; End of the visible list?
        bhs     .rails                  ; Next put the scanner over the sky
        move.w  (a2)+,d0                ; Relative X
        move.w  (a2)+,d1                ; Cached distance down the screen
        moveq   #0,d2                   ; Clear unused ink bits
        move.b  (a2),d2                 ; Take the first of the two ink bytes
        addq.l  #2,a2                   ; Skip the other byte too
        add.w   d0,d0                   ; Make a projection index
        move.w  (a3,d0.w),d0            ; Get the pixel column
        move.w  d0,d3                   ; Keep a copy for the bit position
        lsr.w   #4,d3                   ; Which 16-pixel word?
        add.w   d3,d3                   ; Two bytes per word
        add.w   d3,d1                   ; Combine row and column offsets
        lea     (a1,d1.w),a0            ; Locate the word in plane zero
        andi.w  #15,d0                  ; Column inside that word
        add.w   d0,d0                   ; Index a word mask
        move.w  (a4,d0.w),d0            ; High bit is the leftmost pixel
        bsr     sky_ink                 ; Write this ink across all four planes
        bra.s   .stars                  ; Continue with the next star
.rails:
        bsr     map_frame               ; Add the rails and viewing brackets
        ; Project each logical coordinate to the 160-pixel-wide map.
        move.w  origin,d7               ; Keep the scanner's left edge in D7
        movea.l canvas,a1               ; Visible origin
        lea     marks,a2                ; First queued blip
        lea     mapRows(pc),a3          ; Y gives a line offset
        lea     mapColumns(pc),a4       ; Column gives a word offset and mask
        lea     mapIndex,a5             ; World distance gives the column record
.blip:
        cmpa.l  nextMark,a2             ; Any blips left?
        bhs.s   .end
        move.w  (a2)+,d0                ; Read world X
        move.w  (a2)+,d1                ; Height
        move.w  (a2)+,d2                ; And palette number
        cmpi.w  #FIELD_H,d1             ; Is this height represented on the map?
        bhi.s   .blip                   ; Skip values outside the table
        sub.w   d7,d0                   ; Measure from the scanner origin
        bpl.s   .x                      ; Already in range
        addi.w  #WORLD_W,d0             ; Wrap into the next copy of the world
.x:
        add.w   d0,d0                   ; Word index into mapIndex
        move.w  (a5,d0.w),d0            ; Offset of the four-byte column record
        add.w   d1,d1                   ; Two bytes per height
        move.w  (a3,d1.w),d1            ; Get the screen row in bytes
        add.w   (a4,d0.w),d1            ; Add the word offset
        lea     (a1,d1.w),a0            ; Point at the first plane
        move.w  2(a4,d0.w),d0           ; Get the two-pixel mask
        cmpi.w  #1,d0                   ; Did shifting leave just bit zero?
        bne.s   .paint                  ; Otherwise both pixels fit one word
        ; A pair beginning at bit zero crosses into the next word.
        move.w  d2,d5                   ; Keep the colour over sky_ink
        bsr     sky_ink                 ; Paint the rightmost bit of this word
        addq.l  #2,a0                   ; Step to the next word
        move.w  #$8000,d0               ; Select its leftmost pixel
        move.w  d5,d2                   ; Restore the original colour
.paint:
        ; Most markers in a pod release are red swarmers.
        cmpi.w  #COL_RED,d2             ; Is the marker red?
        bne.s   .colour                 ; Other colours use the shared dispatcher
        or.w    d0,(a0)                 ; Set plane zero
        not.w   d0                      ; Invert to protect neighbouring pixels
        and.w   d0,PLANE(a0)            ; Clear plane one
        and.w   d0,2*PLANE(a0)          ; Clear plane two
        and.w   d0,3*PLANE(a0)          ; Clear plane three for exact red
        bra.s   .blip                   ; Next marker
.colour:
        bsr     sky_ink                 ; Paint any other ink
        bra.s   .blip                   ; Continue with the remaining blips
.end:
        movem.l (sp)+,d4-d7/a2-a5
        rts

starBits:
        dc.w    $8000,$4000,$2000,$1000,$800,$400,$200,$100  ; Columns 0 through 7
        dc.w    $80,$40,$20,$10,8,4,2,1  ; Columns 8 through 15
mapRows:
map_i   set 0                           ; Begin at ground level
        rept FIELD_H+1                  ; Include the topmost accepted coordinate
        dc.w (30-map_i*25/384)*STRIDE   ; Precompute the upward step from row 30
map_i   set map_i+1                     ; Next logical height
        endr
mapColumns:
map_i   set 0                           ; Start at the scanner's left edge
        rept 160                        ; One record per map pixel
        dc.w 10+2*(map_i/16),$c000>>(map_i&15)  ; X 80 starts at byte ten, blips are two bits wide
map_i   set map_i+1                     ; Next map column
        endr

; Replace only the requested bits, including over the ridge or earlier
; markers. One colour dispatch replaces four per-plane conditional paths.
sky_ink:
        move.w  d0,d3                   ; Copy the selected bits
        not.w   d3                      ; Complement clears just those positions
        add.w   d2,d2                   ; Two-byte jump entries
        move.w  .jump(pc,d2.w),d2       ; Take the displacement for this colour
        jmp     .jump(pc,d2.w)          ; Branch relative to the table
.jump:
        dc.w    .ink0-.jump             ; Black clears all four planes
        dc.w    .ink1-.jump
        dc.w    .ink2-.jump
        dc.w    .ink3-.jump
        dc.w    .ink4-.jump
        dc.w    .ink5-.jump
        dc.w    .ink6-.jump
        dc.w    .ink7-.jump
        dc.w    .ink8-.jump
        dc.w    .ink9-.jump
        dc.w    .ink10-.jump
        dc.w    .ink11-.jump
        dc.w    .ink12-.jump
        dc.w    .ink13-.jump
        dc.w    .ink14-.jump
        dc.w    .ink15-.jump

; VASM builds sixteen small painting routines. A one in the ink number selects
; an OR with D0. A zero selects an AND with D3. Each routine therefore
; replaces precisely the masked pixels with no further tests.
sky_write macro                         ; Macro argument is the four-bit ink
        ifne (\1)&1                     ; Check the low bit during assembly
        or.w    d0,(a0)                 ; Set the stroke
        else
        and.w   d3,(a0)                 ; Or erase it from the first plane
        endc
        ifne (\1)&2                     ; Test ink bit one
        or.w    d0,PLANE(a0)            ; Set plane one
        else
        and.w   d3,PLANE(a0)            ; Clear plane one
        endc
        ifne (\1)&4                     ; Test ink bit two
        or.w    d0,2*PLANE(a0)          ; Set plane two
        else
        and.w   d3,2*PLANE(a0)          ; Clear plane two
        endc
        ifne (\1)&8                     ; Test the high colour bit
        or.w    d0,3*PLANE(a0)          ; Set plane three
        else
        and.w   d3,3*PLANE(a0)          ; Clear plane three
        endc
        rts
        endm
.ink0: sky_write 0                      ; Ink zero clears all four bits
.ink1: sky_write 1                      ; Red sets only plane zero
.ink2: sky_write 2                      ; Yellow sets only plane one
.ink3: sky_write 3                      ; Green combines planes zero and one
.ink4: sky_write 4
.ink5: sky_write 5
.ink6: sky_write 6
.ink7: sky_write 7                      ; White sets the low three bits
.ink8: sky_write 8                      ; Brown uses only plane three
.ink9: sky_write 9
.ink10: sky_write 10
.ink11: sky_write 11
.ink12: sky_write 12
.ink13: sky_write 13
.ink14: sky_write 14
.ink15: sky_write 15                    ; Ink 15 sets every plane

; Static rails on a cleared HUD. The lower rail can overlap stars, so
; replace all four planes. Top and vertical strokes use only set planes.
map_frame:
        movea.l current,a0              ; Active player's record
        moveq   #0,d7                   ; Prepare an unsigned wave number
        move.w  P_WAVE(a0),d7           ; Wave controls the frame colour
        divu    #7,d7                   ; Seven-colour cycle
        swap    d7                      ; Bring down the remainder
        addq.w  #1,d7                   ; Skip black
        movea.l canvas,a0               ; Screen origin
        lea     10(a0),a1               ; Top rail starts at X 80
        lea     32*STRIDE(a0),a0        ; Lower rail spans the screen at line 32
        moveq   #3,d6                   ; One pass per plane
.plane:
        lsr.w   #1,d7                   ; Shift the next colour bit into carry
        bcs.s   .set                    ; This plane contributes to the colour
        moveq   #0,d1                   ; Paint zeros on the lower rail only
        bra.s   .base                   ; Skip upper strokes on an empty plane
.set:
        moveq   #-1,d1                  ; All bits on across the rail
        movea.l a1,a2                   ; Use a temporary write pointer
        rept 5                          ; Five longs span 160 pixels
        move.l  d1,(a2)+                ; Write 32 pixels and step right
        endr
        movea.l a1,a2                   ; Start back at the left edge
        moveq   #7,d0                   ; Eight groups of four rows
.side:
map_j   set 0                           ; First offset in the group
        rept 4                          ; Unroll four pairs of side strokes
        ori.w   #$8000,map_j(a2)        ; Left edge at X 80
        ori.w   #$8000,map_j+20(a2)     ; Right edge 20 bytes farther along
map_j   set map_j+STRIDE                ; Next line
        endr
        lea     4*STRIDE(a2),a2         ; Move the base down by four lines
        dbra    d0,.side                ; Cover the full 32-line height
.base:
        rept 10                         ; Ten longs span 320 pixels
        move.l  d1,(a0)+                ; Replace stars with this plane's rail bits
        endr
        lea     PLANE-40(a0),a0         ; Finish the 48-byte plane step
        lea     PLANE(a1),a1            ; Next plane for the upper rail
        dbra    d6,.plane               ; Process all four ink bits

        ; White brackets from X=150 to 170 on rows 1..3 and 28..30.
        movea.l canvas,a0               ; Return to plane zero
        lea     18(a0),a0               ; Word at X 144 covers the bracket's left edge
        move.l  #$03ffffe0,d0           ; Filled horizontal bar mask
        move.l  #$02000020,d1           ; Just the two ends
        moveq   #2,d2                   ; White sets the first three planes
.bracket:
        or.l    d0,STRIDE(a0)           ; Upper bar
        or.l    d0,30*STRIDE(a0)        ; Lower bar
        or.l    d1,2*STRIDE(a0)         ; Two short strokes below the top
        or.l    d1,3*STRIDE(a0)
        or.l    d1,28*STRIDE(a0)        ; Matching strokes above the bottom
        or.l    d1,29*STRIDE(a0)
        lea     PLANE(a0),a0            ; Next bit of the colour
        dbra    d2,.bracket             ; All three low planes now set
        not.l   d0                      ; Prepare to clear plane three
        not.l   d1                      ; Invert the ends too
        and.l   d0,STRIDE(a0)           ; Clear the high bit under each bar
        and.l   d0,30*STRIDE(a0)
        and.l   d1,2*STRIDE(a0)         ; Clear the high bit at the upper ends
        and.l   d1,3*STRIDE(a0)
        and.l   d1,28*STRIDE(a0)        ; And at the lower ends
        and.l   d1,29*STRIDE(a0)
        rts

; As in WCBackground the nose cycles through all seven swatches,
; two ticks per colour. Two pixels touch the middle of each body at
; logical X=171 or 597. The body blit follows and leaves this gap clear.
draw_tips:
        move.w  tipInk,d4               ; Current phase of the bomb colour cycle
        lsr.w   #1,d4                   ; Two ticks per ink
        addq.w  #1,d4                   ; Use inks 1 through 7
        movea.l canvas,a1               ; Locate the left panel
        lea     8(a1),a1                ; Word containing the first rack
        move.w  #$0300,d5               ; Two adjacent nose pixels
        move.w  stats+P_BOMBS,d6        ; Bombs left for player one
        bsr.s   .rack                   ; Paint the left rack
        cmpi.w  #2,players              ; Another player?
        bne.s   .end
        lea     22(a1),a1               ; Move across to the other panel
        move.w  #$0180,d5               ; Align the pair with the mirrored body
        move.w  stats+P_SIZE+P_BOMBS,d6  ; Count the second player's supply
.rack:
        tst.w   d6                      ; Any bombs to show?
        beq.s   .end
        lea     28*STRIDE(a1),a0        ; Bottom position of the stack
        cmpi.w  #6,d6                   ; Will the icons fit individually?
        bls.s   .loop                   ; Use one nose per bomb
        lea     6*STRIDE(a1),a0         ; Otherwise show just the top icon with a count
        moveq   #1,d6                   ; One nose for the whole supply
.loop:
        move.w  d5,d0                   ; Pass a fresh copy of the mask
        move.w  d4,d2                   ; Current ink
        bsr     sky_ink                 ; Replace the two pixels
        lea     -5*STRIDE(a0),a0        ; Five physical rows higher
        subq.w  #1,d6                   ; Count a nose just drawn
        bne.s   .loop                   ; Repeat up the rack
.end:
        rts

; D0 is the source pixel displacement. A0 and A1 point to source and
; destination. D1 and D2 are the byte skips between rows, D3 the packed blit
; size. For X = 5 advance one word and shift right eleven pixels. Together
; that moves the image left by five.
; Read an additional word to the left. A forward right shift of (-x)&15
; discards the carry from the preceding row in that hidden word.
scroll_strip:
        move.w  d0,d4                   ; Preserve the fine position
        addi.w  #15,d4                  ; Round up to the next word boundary
        lsr.w   #4,d4                   ; Count complete words
        add.w   d4,d4                   ; Two bytes each
        adda.w  d4,a0                   ; Advance through the source strip
        neg.w   d0                      ; Work back from the rounded boundary
        andi.w  #15,d0                  ; Right shift from zero to fifteen
        ror.w   #4,d0                   ; Place it in the high control nibble
        ori.w   #$09f0,d0               ; Copy A directly to D
        move.w  d0,$40(a6)              ; Set BLTCON0
        clr.w   $42(a6)                 ; Forward blit, no B shift
        move.l  #-1,$44(a6)             ; Pass both edge words unchanged
        move.l  a0,$50(a6)              ; BLTAPT starts at the chosen source word
        move.l  a1,$54(a6)              ; BLTDPT includes the extra word on the left
        move.w  d1,$64(a6)              ; BLTAMOD skips unused strip data
        move.w  d2,$66(a6)              ; BLTDMOD advances to the next line
        move.w  d3,$58(a6)              ; BLTSIZE starts the scroll
        rts

; A2 selects the player's record and D7 the panel. Show only spare ships for
; the current player. A waiting player has every remaining ship in reserve.
draw_vitals:
        move.w  P_LIVES(a2),d6          ; Total lives remaining
        cmp.w   active,d7               ; Is this the pilot in flight?
        bne     .score                  ; All ships on standby for the other pilot
        tst.w   d6                      ; Guard against zero lives
        beq     .hidden
        subq.w  #1,d6                   ; Omit the ship we are flying
.hidden:
        tst.w   scoreHidden             ; Is the active score blinking off?
        bne     .lives                  ; Hide the digits but still show the supplies
.score:
        lea     hudNumber,a0            ; Buffer for the decimal digits
        move.l  P_SCORE(a2),d0          ; Use the full unsigned score
        jsr     utoa                    ; A0 returns at the terminator
        suba.l  #hudNumber,a0           ; Subtract the start to get digit count
        move.w  #632,d0                 ; Right panel grows to the right
        tst.w   d7                      ; Which panel?
        bne     .digits
        move.l  a0,d0                   ; For the left panel use the digit count
        mulu    #17,d0                  ; Allow 17 units per character
        neg.w   d0                      ; Grow to the left
        addi.w  #148,d0                 ; Anchor the end at 148
.digits:
        lea     hudNumber,a0            ; Read back the converted score
        move.w  #417,d1                 ; Above the playfield
        move.w  scoreInk,d2             ; Current cycling colour
        bsr     text                    ; Queue the digits
.lives:
        move.w  #129,d5                 ; First spare ship's X
        moveq   #20,d4                  ; Small hull icon in the art table
        cmpi.w  #3,d6                   ; Can three or fewer represent the supply?
        bls     .icons                  ; Draw them individually
        move.w  #442,d1                 ; Otherwise use the ship row for a count
        bsr     hud_count               ; Leave one icon to accompany the number
.icons:
        subq.w  #1,d6                   ; Check for another reserve
        bmi     .bombs                  ; Move on when none remain
        move.w  d4,d0                   ; Select the small hull
        moveq   #0,d1                   ; First pose
        move.w  d5,d2                   ; Copy the left-side position
        tst.w   d7                      ; Right panel?
        beq     .ship
        neg.w   d2                      ; Reflect about the centre
        addi.w  #768,d2                 ; X becomes 768 minus X
.ship:
        move.w  #442,d3                 ; Ship row
        jsr     sprite                  ; Queue this spare
        subi.w  #44,d5                  ; Step towards the edge
        bra     .icons                  ; Try the next
.bombs:
        move.w  P_BOMBS(a2),d6          ; Fetch the bomb supply
        move.w  #414,d5                 ; Start low and stack upwards
        cmpi.w  #6,d6                   ; Room for six icons
        bls     .bomb                   ; Show them all if possible
        move.w  #467,d1                 ; Use the top position for larger supplies
        bsr     hud_count               ; Queue the multiplier
        move.w  #467,d5                 ; Place its single icon at the top
.bomb:
        subq.w  #1,d6                   ; One fewer bomb to draw
        bmi     .out                    ; No more icons
        moveq   #DB_SMARTBOMB,d0        ; Select the bomb body
        moveq   #0,d1                   ; First pose
        move.w  #162,d2                 ; Left panel X
        move.w  d5,d3                   ; Height in the stack
        tst.w   d7                      ; Whose rack?
        beq     .drop
        neg.w   d0                      ; Mirror the right-hand body
        move.w  #606,d2                 ; Symmetric X across the view
.drop:
        jsr     sprite                  ; Queue the body over the coloured tip
        addi.w  #12,d5                  ; Step up twelve logical units
        bra     .bomb                   ; Continue to the top
.out:
        rts

; Replace a crowded row with one symbol and an X followed by the count.
; Preserve D1 because decimal conversion uses it as scratch.
hud_count:
        move.w  d1,-(sp)                ; Save the row height
        lea     hudNumber,a0            ; Temporary text buffer
        move.b  #'X',(a0)+              ; Prefix the number with X
        moveq   #0,d0                   ; Prepare an unsigned long
        move.w  d6,d0                   ; Use the full supply
        jsr     utoa                    ; Append digits and a terminator
        move.w  (sp)+,d1                ; Recover the height
        moveq   #32,d0                  ; Left panel text position
        tst.w   d7                      ; Which player?
        beq     .write
        move.w  #654,d0                 ; Right panel position
.write:
        lea     hudNumber,a0            ; Start at the prefix
        move.w  scoreInk,d2             ; Match the score colour
        jsr     text                    ; Queue the multiplier
        moveq   #1,d6                   ; Caller now needs only one symbol
        rts

        section vars,bss
mapIndex:   ds.w WORLD_W                ; Column record offset for every world X
starHeads:  ds.l 128                    ; First star in each strip
starHeadsEnd:
stars:      ds.b 16*200                 ; Two hundred fixed-size records
seen:       ds.b 6*200                  ; X, row offset and colour pair for each lit star
seenEnd:    ds.l 1                      ; One past the collected stars
origin:     ds.w 1                      ; Wrapped left edge of the scanner
blinkTime:  ds.w 1                      ; Time to next score blink
scoreInk:   ds.w 1                      ; Cycling digit colour
scoreHidden: ds.w 1                     ; Suppress only the active score
tipInk:     ds.w 1                      ; Bomb nose phase from 0 through 13
podInk:     ds.w 1                      ; Alternating pod marker bit
hudNumber:  ds.b 16                     ; Decimal score or supply multiplier
