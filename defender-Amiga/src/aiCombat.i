; Collision tests stay in logical 16.16 coordinates. One whole unit is 65536,
; so multiplying a full dimension by 32768 gives its half extent, including
; the fraction for an odd size.
; WCSpriteManager's first frame sets the pivot. Half widths and heights
; include the scale of 3. World rectangles retain their frame-zero width
; even when the drawn bomber rolls onto its side.
ai_extents:
        dc.l    0,0,45*32768,18*32768   ; Unused slot zero, then the 45 by 18 ship
        dc.l    21*32768,24*32768,21*32768,24*32768  ; Lander and mutant share 21 by 24 bounds
        dc.l    33*32768,12*32768,21*32768,21*32768  ; Baiter then bomber
        dc.l    21*32768,21*32768,15*32768,12*32768  ; Pod then swarmer
        dc.l    9*32768,24*32768,9*32768,9*32768,9*32768,9*32768  ; Human, mine and bullet

; a2 actor -> d0 left, d1 bottom, d2 right, d3 top in world coordinates.
ai_box:
        move.l  A_X(a2),d0              ; Begin at the world centre
        move.l  A_Y(a2),d1              ; Height in the same units
        move.w  A_ID(a2),d2             ; Type selects the size pair
        cmpi.w  #DB_BOMBER,d2           ; Only the bomber rolls around a moving pivot
        bne.s   .plain                  ; Other centres are ready
        move.w  A_FRAME(a2),d2          ; Index one of sixteen roll steps
        lea     ai_roll_x(pc),a0        ; Use the same offsets as ai_draw
        move.b  (a0,d2.w),d3            ; Read horizontal correction as a signed byte
        ext.w   d3                      ; Fill the word with its sign
        swap    d3                      ; Place it above the fraction
        clr.w   d3                      ; Clear the fractional part
        add.l   d3,d0                   ; Correct the horizontal centre
        move.b  16(a0,d2.w),d3          ; Y table follows the sixteen X entries
        ext.w   d3                      ; Sign-extend the vertical correction
        swap    d3                      ; Convert it to fixed point
        clr.w   d3                      ; No fractional displacement
        add.l   d3,d1                   ; Correct the height
        moveq   #DB_BOMBER,d2           ; Restore the ID for the size lookup
.plain:
        lsl.w   #3,d2                   ; Two longs per pair
        lea     ai_extents(pc),a0       ; Base of the size table
        adda.w  d2,a0                   ; Select this actor's pair
        move.l  d0,d2                   ; Keep X to form the right edge
        move.l  d1,d3                   ; Keep Y to form the top
        sub.l   (a0),d0                 ; Left is X minus half width
        add.l   (a0)+,d2                ; Right is X plus half width, then advance
        sub.l   (a0),d1                 ; Bottom is Y minus half height
        add.l   (a0),d3                 ; Top is Y plus half height
        rts

; First find a loose rectangle covering the ship and all beams. Most actors
; can be rejected using whole units alone. Spend the full four-edge
; comparisons only on nearby actors. D0.W on return tells match_play whether
; the ship survived.
; Each beam chooses its nearest hit from the initial set before any target
; detaches. During this pass, use the copy nearest the camera (the ship
; and the entire lifetime of every beam are within half a world of it).
game_collisions:
        movem.l d4-d7/a2-a5,-(sp)
        move.w  #1,ai_alive             ; Assume survival until a contact
        move.l  world_x,d0              ; Start at the ship's world position
        sub.l   camera,d0               ; Measure from the camera
        bpl.s   .ship                   ; Ordinary view
        addi.l  #AI_WORLD,d0            ; Allow for a view through the seam
.ship:
        subi.l  #45*32768,d0            ; Half the ship is 22.5 units
        move.l  d0,ai_left              ; Keep the precise left edge
        addi.l  #45*AI_ONE,d0           ; Add the full width
        move.l  d0,ai_ship_right        ; Precise right edge
        move.w  ai_left,d2              ; D2 starts the coarse horizontal interval
        move.w  ai_ship_right,d3        ; D3 holds its other end
        move.l  player_y,d0             ; Start at the hull centre
        subi.l  #9*AI_ONE,d0            ; Drop by half its height
        move.l  d0,ai_bottom            ; Precise bottom
        move.w  ai_bottom,d6            ; D6 is the lowest whole Y to consider
        addi.l  #18*AI_ONE,d0           ; Full height from bottom to top
        move.l  d0,ai_ship_top          ; Precise upper edge
        move.w  ai_ship_top,d5          ; D5 is the highest whole Y
        move.w  laser_count,d7          ; How many active beams?
        subq.w  #1,d7                   ; Set up iteration
        bmi.s   .bounds                 ; With no beams the hull alone sets the bounds
        lea     lasers,a4               ; Read one laser record at a time
        lea     ai_targets,a5           ; Build a parallel list of possible hits
.init:
        clr.l   (a5)+                   ; No actor chosen for this shot
        move.l  #$7fffffff,(a5)+        ; Largest signed distance loses to any real hit
        move.w  L_Y(a4),d0              ; Take the beam's whole height
        cmp.w   d6,d0                   ; Below our current bottom?
        bge.s   .above
        move.w  d0,d6                   ; Lower the bottom if needed
.above:
        addq.w  #1,d0                   ; Each beam is one unit high
        cmp.w   d5,d0                   ; Does the top need extending?
        ble.s   .below
        move.w  d0,d5                   ; Raise the top
.below:
        move.w  L_X(a4),d0              ; Left edge even when firing left
        cmp.w   d2,d0                   ; Compare with the current minimum
        bge.s   .higher
        move.w  d0,d2                   ; Extend towards the left
.higher:
        add.w   L_WIDTH(a4),d0          ; Compute the whole-unit right edge
        cmp.w   d3,d0                   ; Does this reach farther right?
        ble.s   .narrow
        move.w  d0,d3                   ; Extend the right boundary
.narrow:
        lea     L_SIZE(a4),a4           ; Next laser
        dbra    d7,.init                ; Each shot begins with its own empty target
.bounds:
        ; Conservative world strip containing every laser and the hull.
        ; Allow 24 units for the widest half-sprite (16.5), the bomber
        ; pivot and truncation of screen X, beam span and camera.
        subi.w  #20,d6                  ; Expand below the lowest possible hit
        addi.w  #20,d5                  ; Allow a nearby centre above the top too
        sub.w   d6,d5                   ; Convert the range to a height
        move.w  d5,ai_span              ; Cache for the actor loop
        move.w  d6,ai_low               ; Retain the bottom for relative tests
        subi.w  #24,d2                  ; Expand the horizontal interval on both sides
        addi.w  #24,d3
        sub.w   d2,d3                   ; Convert the right edge into a span
        move.w  d3,d5                   ; Keep the width in a register
        move.w  d3,ai_span_x            ; Save a copy while D5 counts beams
        move.w  camera,d6               ; Start at the camera's integer X
        add.w   d2,d6                   ; Convert the left edge back to world X
        bpl.s   .upper                  ; Did it wrap left?
        addi.w  #WORLD_W,d6             ; Bring it into the world
.upper:
        cmpi.w  #WORLD_W,d6             ; Check the right seam too
        blo.s   .strip                  ; Inside already
        subi.w  #WORLD_W,d6             ; Remove one world width
.strip:
        lea     ai_order,a3             ; Visit every actor in the original order
        move.w  ai_count,d7             ; Capture the number of candidates
        subq.w  #1,d7                   ; Prepare DBRA
        bmi     .done                   ; Empty world leaves the ship safe
.loop:
        movea.l (a3)+,a2                ; Follow a stable slot pointer
        move.w  A_X(a2),d0              ; Begin with cheap integer tests
        sub.w   d6,d0                   ; Measure from the strip's left edge
        bpl.s   .test                   ; Positive distance is ready
        addi.w  #WORLD_W,d0             ; Wrap the distance through the seam
.test:
        cmp.w   d5,d0                   ; Within the expanded horizontal range?
        bhi     .next                   ; Too far across the world
        move.w  A_Y(a2),d0              ; Now test whole height
        sub.w   ai_low,d0               ; Measure from the bottom of the strip
        cmp.w   ai_span,d0              ; Unsigned comparison also rejects negative offsets
        bhi     .next                   ; Too far above or below
        tst.w   A_ENTRY(a2)             ; Still forming from pieces?
        bne     .next                   ; An arrival cannot be struck yet
        bsr     ai_box                  ; Get exact left, bottom, right and top

; Work relative to the camera just like the beams. Move both edges by the same
; world width, so a target straddling the seam keeps its real size.
        move.l  camera,d4               ; Preserve the camera while shifting both edges
        sub.l   d4,d0                   ; Translate the left edge
        sub.l   d4,d2                   ; Translate the right edge
        cmpi.l  #-AI_HALF,d0            ; Is a copy to the right closer?
        bge.s   .positive
        addi.l  #AI_WORLD,d0            ; Use the next copy of the left edge
        addi.l  #AI_WORLD,d2            ; And its matching right edge
        bra.s   .weapons
.positive:
        cmpi.l  #AI_HALF,d0             ; Is a copy to the left closer?
        blt.s   .weapons                ; Already within half a world
        subi.l  #AI_WORLD,d0            ; Use the previous copy
        subi.l  #AI_WORLD,d2            ; Move the other edge with it
.weapons:
        move.w  laser_count,d5          ; How many beams can strike this actor?
        subq.w  #1,d5                   ; D5 now counts beams
        bmi.s   .hull                   ; No shots, but contact still matters
        cmpi.w  #DB_BOMB,A_ID(a2)       ; Mines and bullets begin at DB_BOMB
        bhs.s   .hull                   ; They can hit the ship but beams pass them
        lea     lasers,a4               ; Start with the first beam
        lea     ai_targets,a5           ; Match each beam with its saved best hit
.beam:
        move.l  L_Y(a4),d4              ; Bottom of this beam

; Intervals must overlap, so two edges that merely touch count as a miss. Keep
; the actor edges in D0 through D3 intact for the ship test that follows.
        cmp.l   d3,d4                   ; Compare with actor top
        bge.s   .advance                ; Beam entirely above
        addi.l  #AI_ONE,d4              ; Top of the one-unit beam
        cmp.l   d1,d4                   ; Compare with actor bottom
        ble.s   .advance                ; Beam entirely below
        move.l  L_X(a4),d4              ; Beam's left edge
        cmp.l   d2,d4                   ; Compare with actor right
        bge.s   .advance                ; Beam entirely to the right
        add.l   L_WIDTH(a4),d4          ; Add the exact width
        cmp.l   d0,d4                   ; Compare with actor left
        ble.s   .advance                ; Beam entirely to the left
        tst.w   L_DIR(a4)               ; Overlap, so measure along the firing direction
        bmi.s   .reverse                ; Leftward shots enter from the right
        move.l  d0,d4                   ; Near face of the actor for a rightward shot
        sub.l   L_X(a4),d4              ; Distance from beam start to that face
        bra.s   .nearest
.reverse:
        sub.l   d2,d4                   ; Beam right minus actor right for a leftward shot
.nearest:
        cmp.l   4(a5),d4                ; Is this nearer than our saved hit?
        bge.s   .advance                ; Keep the first actor on a tie
        move.l  a2,(a5)                 ; Remember the nearer slot
        move.l  d4,4(a5)                ; Save its distance for the next comparison
.advance:
        lea     L_SIZE(a4),a4           ; Next beam
        addq.l  #8,a5                   ; Next pointer and distance pair
        dbra    d5,.beam                ; Test all beams against these same bounds
.hull:
        move.w  ai_span_x,d5            ; Recover the broad search width
        cmp.l   ai_ship_right,d0        ; Actor starts beyond the ship's right?
        bge.s   .next                   ; No contact
        cmp.l   ai_left,d2              ; Actor ends before its left?
        ble.s   .next
        cmp.l   ai_ship_top,d1          ; Compare actor bottom with ship top
        bge.s   .next                   ; Entirely above
        cmp.l   ai_bottom,d3            ; Compare actor top with ship bottom
        ble.s   .next                   ; Entirely below
        cmpi.w  #DB_HUMAN,A_ID(a2)      ; We have contact with the hull
        bne.s   .death                  ; Any nonhuman contact is lethal
        cmpi.w  #H_FALL,A_STATE(a2)     ; Is this person falling?
        bne.s   .next                   ; Only falling people can be caught
        move.l  d0,d4                   ; Preserve contact X
        move.l  d1,d5                   ; And contact Y
        bsr     ai_catch                ; Add this human to the passengers
        move.w  #500,d0                 ; Reward the catch immediately
        jsr     game_score              ; A delivery can earn another award
        moveq   #SND_HUMANCATCH,d0      ; Select the rescue sound
        jsr     sound_play              ; Play on contact
        swap    d4                      ; Bring the integer X down
        swap    d5                      ; Do the same for Y
        move.w  d4,d2                   ; Place the points beside the rescue
        subi.w  #48,d2                  ; Shift the label left
        move.w  d5,d3                   ; Keep the contact height
        move.w  #500,d0                 ; Value to display
        jsr     fx_score                ; Queue the floating award
        move.w  ai_span_x,d5            ; Restore D5 for the next actor
        bra.s   .next                   ; A rescue leaves the ship alive
.death:
        clr.w   ai_alive                ; Remember the loss until the end of the pass
        clr.l   velocity                ; Stop scrolling with the ship
        jsr     fx_ship                 ; Start the player burst
        move.w  #1,A_DEAD(a2)           ; Mark the other actor for removal
        bsr     ai_lose_cargo           ; Passengers are lost with the ship
.next:
        dbra    d7,.loop                ; Continue evaluating this same scene

; Every beam has now chosen a target. Resolve in beam order. A4 reads the
; originals and A3 packs the misses back into the array, advancing only when a
; beam survives.
        move.w  laser_count,d7          ; Original number of shots
        subq.w  #1,d7                   ; One visit per target record
        bmi.s   .done                   ; No beam results to resolve
        lea     ai_targets,a5           ; Read from the first saved choice
        lea     lasers,a4               ; Start of the beam array
        movea.l a4,a3                   ; First place for a surviving beam
.resolve:
        movea.l (a5),a2                 ; Take the closest target pointer
        addq.l  #8,a5                   ; Skip its distance too
        move.l  a2,d0                   ; Test for a null choice
        beq.s   .keep                   ; A miss keeps flying
        subq.w  #1,laser_count          ; A hit consumes this beam
        bsr     ai_explode              ; Mark its chosen actor and start the burst
        lea     L_SIZE(a4),a4           ; Advance the reader alone
        bra.s   .more
.keep:
        cmpa.l  a3,a4                   ; Did an earlier hit leave a gap?
        beq.s   .same                   ; If not, leave the record where it is
        rept    L_SIZE/4                ; Copy six longs for a 24-byte beam
        move.l  (a4)+,(a3)+             ; Both pointers advance together
        endr
        bra.s   .more                   ; Continue after filling the gap
.same:
        lea     L_SIZE(a4),a4           ; Skip the unchanged record
        movea.l a4,a3                   ; Keep the writer level with the reader
.more:
        dbra    d7,.resolve             ; Use the original loop count despite removals
.done:
        moveq   #0,d0                   ; Clear the upper return bits
        move.w  ai_alive,d0             ; One means alive, zero means a fatal contact
        movem.l (sp)+,d4-d7/a2-a5
        rts

        section vars,bss
ai_alive:       ds.w    1               ; Survival flag shared across all contacts
ai_span:        ds.w    1               ; Height of the coarse search area
ai_span_x:      ds.w    1               ; Width restored after each beam loop
ai_low:         ds.w    1               ; Lower edge in whole units
ai_left:        ds.l    1               ; Exact left edge of the hull
ai_ship_right:  ds.l    1               ; Exact right edge
ai_bottom:      ds.l    1               ; Exact bottom of the hull
ai_ship_top:    ds.l    1               ; Exact top
ai_targets:     ds.l    10*2            ; One slot pointer and signed distance per beam
        section code,code
