; Deferred visual effects. The list tracks entire bursts rather than one
; object per particle. Origins are in the world so they scroll with it.
        section code,code

; There are two lists. fx_list keeps effects alive over many ticks. fx_picture
; is a snapshot of just the particle effects for the current picture.
; Rewinding the latter leaves the former untouched.
reset_particles:
        move.l  #fx_picture,fx_end      ; Empty the drawing batch by moving its end
        rts

FX_MAX          equ 192                 ; Maximum simultaneous effects
FX_KIND         equ 0                   ; Zero selects a grid of sprite pieces
FX_ID           equ 2                   ; Signed image ID or value to display
FX_TTL          equ 4                   ; Lifetime measured in ticks
FX_AGE          equ 6                   ; Steps since the effect began
FX_X            equ 8                   ; World X at creation
FX_Y            equ 10                  ; Height of the origin
FX_DX           equ 12                  ; Horizontal drift or pattern seed
FX_DY           equ 14                  ; Vertical drift for a grid
FX_MIRROR       equ 16                  ; Reverse the order of grid columns
FX_WIDTH        equ 18                  ; Width used while drawing a fragment
FX_SIZE         equ 20                  ; Bytes per effect record

; d0 = signed template id or score, d1 = signed lifetime, d2/d3 = screen
; position. A negative lifetime indicates mirrored ship reassembly.

; Store a whole burst in twenty bytes. A0 returns the new record. D0 copies
; its address so callers can branch on zero when no slot remains.
fx_append:
        move.l  d4,-(sp)                ; Preserve the caller's work register
        move.w  fx_count,d4             ; First unused index
        cmpi.w  #FX_MAX,d4              ; At the list limit?
        bhs     .full                   ; Avoid an out-of-bounds record
        addq.w  #1,fx_count             ; Count the new effect
        mulu.w  #FX_SIZE,d4             ; Turn its index into bytes
        lea     fx_list,a0              ; Base of persistent effects
        adda.w  d4,a0                   ; Address the free record
        clr.w   FX_KIND(a0)             ; Default to a sprite grid
        move.w  d0,FX_ID(a0)            ; Keep the sign for assembly or destruction
        clr.w   FX_MIRROR(a0)           ; Start with ordinary orientation
        tst.w   d1                      ; Is the lifetime carrying a mirror request?
        bpl     .ttl                    ; Positive already gives the duration
        neg.w   d1                      ; Recover the number of ticks
        move.w  #1,FX_MIRROR(a0)        ; Remember to reverse the columns
.ttl:
        move.w  d1,FX_TTL(a0)           ; Store a positive lifetime
        clr.w   FX_AGE(a0)              ; Start at age zero

; Callers give us a screen X. Add the left edge of the view to pin the effect
; to the terrain. At paint time subtract the then-current camera, so the
; pieces move past us as we fly.
        add.w   camera,d2               ; Convert to whole world units
        bpl     .right                  ; No crossing at the left
        addi.w  #WORLD_W,d2             ; Wrap a negative origin
.right:
        cmpi.w  #WORLD_W,d2             ; Check the opposite seam
        blt     .origin                 ; Already inside the world
        subi.w  #WORLD_W,d2             ; Subtract one circumference
.origin:
        move.w  d2,FX_X(a0)             ; Keep the wrapped X
        move.w  d3,FX_Y(a0)             ; Y needs no camera correction
        clr.l   FX_DX(a0)               ; Clear both adjacent drift words
        move.l  (sp)+,d4                ; Restore scratch
        move.l  a0,d0                   ; Set condition flags from the valid address
        rts
.full:
        move.l  (sp)+,d4                ; Balance the stack on failure too
        move.w  #1,fx_overflow          ; Record the capacity problem
        moveq   #0,d0                   ; Zero tells the caller to skip setup
        rts

; A positive template pulls pieces together to form an actor. Negate the
; template for an explosion. This sign is independent of the mirror flag
; carried by the duration.
fx_slices:
        cmpi.w  #DB_BULLET,d0           ; Check the positive end of the image table
        bgt     .out                    ; No grid for a larger ID
        cmpi.w  #-DB_BULLET,d0          ; Check the negative end
        blt     .out                    ; Avoid indexing beyond the same table
        tst.w   d0                      ; Zero denotes the logo
        beq     .out                    ; The opening sequence draws that larger grid
        bsr     fx_append               ; Reserve an effect record
        beq     .out                    ; Stop if full
        tst.w   FX_ID(a0)               ; Read the signed template back
        bpl     .out                    ; An arrival stays centred
        move.l  a2,-(sp)                ; Preserve the current actor
        movea.l a0,a2                   ; Keep the record across random_visual
        moveq   #11,d0                  ; Eleven possible horizontal drifts
        jsr     random_visual
        subq.w  #5,d0                   ; Centre the roll on zero
        move.w  d0,FX_DX(a2)            ; Store -5 through +5 units per tick
        moveq   #11,d0                  ; Draw an independent vertical drift
        jsr     random_visual
        subq.w  #5,d0                   ; Centre it too
        move.w  d0,FX_DY(a2)            ; Keep both speeds for the lifetime
        movea.l (sp)+,a2                ; Restore the actor pointer
.out:
        rts

fx_score:
        moveq   #45,d1                  ; Score caption lasts about a second and a half
        bsr     fx_append               ; D0 supplies the points and D2,D3 the location
        beq     .out                    ; No record to tag
        move.w  #2,FX_KIND(a0)          ; Select the number drawing routine
.out:
        rts

fx_title:
        move.w  active,d0               ; Identify the pilot taking this turn
        moveq   #60,d1                  ; Allow two seconds for the announcement
        moveq   #0,d2                   ; The title is centred when drawn
        moveq   #0,d3
        bsr     fx_append               ; Use the shared lifetime machinery
        beq     .out                    ; Skip a missing record
        move.w  #4,FX_KIND(a0)          ; Tag it as a turn announcement
.out:
        rts

fx_ship:
        moveq   #DB_PLAYER,d0           ; Use the player's position for the ship burst
        moveq   #45,d1                  ; Nominal lifetime of 45 ticks
        move.w  player_x,d2             ; Whole screen X
        move.w  player_y,d3             ; Whole height
        bsr     fx_append               ; Anchor the burst to this part of the terrain
        beq     .out
        move.w  #6,FX_KIND(a0)          ; Choose the radial explosion
        move.l  a0,-(sp)                ; Protect A0 across the random call
        move.w  #$ffff,d0               ; Pick a starting pattern
        jsr     random_visual           ; Vary the pieces without changing enemy choices
        movea.l (sp)+,a0                ; Recover the burst
        move.w  d0,FX_DX(a0)            ; Replay the same seed at every age
.out:
        rts

; One fragment per three logical units of the visible ridge. A random
; starting phase selects an arrangement of the 7 by 5 velocity grid.
fx_ground:
        moveq   #0,d0                   ; No sprite template for the planet
        move.w  #135,d1                 ; The effect can outlive its visible fragments
        moveq   #0,d2                   ; Start at the left of the current view
        moveq   #0,d3                   ; Terrain samples supply the heights
        bsr     fx_append               ; Convert that left edge to world X
        beq     .out
        move.w  #8,FX_KIND(a0)          ; Select the rock pass
        move.l  a0,-(sp)                ; Keep the record pointer
        move.w  #256,d0                 ; Possible starting points in the scatter table
        jsr     random_visual           ; Choose one for this planet
        movea.l (sp)+,a0                ; Recover the record
        mulu.w  #6,d0                   ; Six bytes per fragment description
        move.w  d0,FX_DX(a0)            ; Save a byte offset for the entire burst
.out:
        rts

; Only advance lifetimes and queue the burst parameters here. A frame
; without a presentation spends no cycles constructing individual shards.

; A2 reads the live records. A3 writes survivors back into the same array. A4
; copies what the painter will need before an expired record is overwritten. A
; caption can go straight into the ordinary letter queue.
effects_run:
        tst.w   fx_count                ; Is anything still active?
        beq     .out                    ; Avoid an empty DBRA loop
        movem.l d4-d7/a2-a5,-(sp)
        lea     fx_list,a2              ; First live effect
        movea.l a2,a3                   ; First slot for a survivor
        lea     fx_picture,a4           ; Start of the new snapshot
        move.w  fx_count,d7             ; Take the original count
        subq.w  #1,d7                   ; Process each original record once
.loop:
        addq.w  #1,FX_AGE(a2)           ; Advance age before choosing this tick's image
        move.w  FX_KIND(a2),d0          ; Read the drawing method
        cmpi.w  #2,d0                   ; A floating score?
        beq     .caption                ; Use the text queue
        cmpi.w  #4,d0                   ; A player announcement?
        beq     .title                  ; Also text
        move.l  (a2),(a4)+              ; Copy kind and template into the picture
        move.l  4(a2),(a4)+             ; Lifetime and age
        move.l  8(a2),(a4)+             ; World origin
        move.l  12(a2),(a4)+            ; Drift or seed
        move.l  16(a2),(a4)+            ; Orientation and width
        bra     .process                ; The paint pass can now run independently
.caption:
        bsr     fx_number               ; Queue the digits
        bra     .process
.title:
        bsr     fx_player_name          ; Queue the pilot's name
.process:
        move.w  FX_AGE(a2),d0           ; Check age after queuing the image
        cmp.w   FX_TTL(a2),d0           ; Compare with the nominal lifetime
        bhi     .expire                 ; Include the picture at lifetime plus one, then expire
        cmpa.l  a2,a3                   ; Has a previous record expired?
        beq     .keep                   ; No hole to fill yet
        move.l  (a2),(a3)               ; Slide the entire survivor into the gap
        move.l  4(a2),4(a3)             ; Copy the updated age too
        move.l  8(a2),8(a3)             ; Preserve the fixed origin
        move.l  12(a2),12(a3)           ; Keep the original drift and seed
        move.l  16(a2),16(a3)           ; Finish the twenty-byte record
.keep:
        lea     FX_SIZE(a3),a3          ; Advance the writer only for a survivor
        bra     .next
.expire:
        subq.w  #1,fx_count             ; Remove one from next tick's count
.next:
        lea     FX_SIZE(a2),a2          ; Advance the reader for every effect
        dbra    d7,.loop                ; Finish the original list
        move.l  a4,fx_end               ; End pointer for the drawing pass
        movem.l (sp)+,d4-d7/a2-a5
.out:
        rts

; Render after background, before the blitter starts the next sprite.
; Each two-row spark uses OR to set bits, so overlapping sparks keep
; the bits from both. Two guard words at either side of the screen
; let a longword write straddle the edge.
paint_particles:
        movem.l d4-d7/a2-a5,-(sp)
        lea     fx_picture,a2           ; Read the snapshot, independent of the live list
        lea     fx_columns,a1           ; Shared column and mask lookup
        movea.l canvas,a3               ; Start at the visible screen
        adda.l  #198*STRIDE,a3          ; Base row 198 leaves space for a second line
.loop:
        cmpa.l  fx_end,a2               ; Any records left?
        bhs     .out
        move.l  a2,-(sp)                ; Drawing helpers can borrow the record pointer
        move.w  FX_KIND(a2),d0          ; Select the particle layout
        beq     .grid                   ; Zero is a sprite grid
        cmpi.w  #6,d0                   ; Is this the player explosion?
        beq     .ship
        bsr     fx_rocks                ; Remaining particle kind is the collapsing ridge
        bra     .next
.grid:
        bsr     fx_grid                 ; Draw the twenty sampled cells
        bra     .next
.ship:
        bsr     fx_burst                ; Draw four rings of sparks
.next:
        movea.l (sp)+,a2                ; Recover the snapshot pointer
        lea     FX_SIZE(a2),a2          ; Move one complete record forward
        bra     .loop                   ; Continue to the saved end
.out:
        movem.l (sp)+,d4-d7/a2-a5
        rts

; The playfield has 167 rows. Since all offsets are negative relative
; to the penultimate display row, even the first one fits signed 16 bits.
fx_rows:
fx_k    set     0                       ; Logical Y starts at the bottom
        rept    FIELD_H                 ; Build an entry for every field height
fx_r    set     fx_k*5/12               ; Convert upward distance to screen lines
        ifgt    fx_r-165                ; Would the two-line mark reach into the instruments?
fx_r    set     165                     ; Limit the rise to 165 rows
        endc
        dc.w    -STRIDE*fx_r            ; Signed byte displacement from line 198
fx_k    set     fx_k+1                  ; Next logical height
        endr

; The mask index is a signed displacement from fx_columns. Widths of
; 1, 2, 3 and 4 pixels are selected by adding 0, 64, 128 or 192.
fx_v    set     1                       ; First mask has one set bit
fx_w    set     1                       ; Begin with one-pixel sparks
        rept    4                       ; Four possible widths
fx_k    set     0                       ; Start at the left edge of a word
        rept    16                      ; Sixteen starting bit positions
        dc.l    fx_v<<(32-fx_k-fx_w)    ; Align the run across two words
fx_k    set     fx_k+1                  ; Move the next mask one pixel right
        endr
fx_v    set     fx_v*2+1                ; Grow the bit pattern from 1 to 3, 7 and 15
fx_w    set     fx_w+1                  ; Increase width to match
        endr
fx_columns:
fx_k    set     0                       ; Begin at logical X zero
        rept    VIEW_W                  ; One pair of offsets per possible X
fx_p    set     fx_k*5/12               ; Scale to a 320-pixel display
        dc.w    2*(fx_p/16),4*(fx_p&15)-256  ; Word offset, then offset back into the mask table
fx_k    set     fx_k+1                  ; Next logical X
        endr

; Closest copy of the origin for screen clipping.
fx_local_x:
        move.w  FX_X(a2),d0             ; World anchor of this effect
        sub.w   camera,d0               ; Translate to the current view
        cmpi.w  #-WORLD_W/2,d0          ; Is the copy to the right closer?
        bge     .right                  ; Check the other seam
        addi.w  #WORLD_W,d0             ; Shift one world right
        rts
.right:
        cmpi.w  #WORLD_W/2,d0           ; At least half a world ahead?
        blt     .out                    ; Keep this copy
        subi.w  #WORLD_W,d0             ; Shift one world left
.out:
        rts

; A 5 by 4 grid, coloured from matching cells of the first frame of
; each sprite. Cell pitch contracts towards the normal sprite scale on
; arrival. Destruction expands three times as quickly and adds drift.
fx_grid:
        bsr     fx_local_x              ; Find the closest copy of the burst
        cmpi.w  #-420,d0                ; Allow for pieces wider than the view
        blt     .out                    ; Too far to the left
        cmpi.w  #VIEW_W+420,d0          ; Apply the same allowance on the right
        bgt     .out                    ; Skip all twenty pieces if well beyond the view
        move.w  d0,d4                   ; Grid centre X
        move.w  FX_Y(a2),d5             ; Centre Y
        move.w  FX_AGE(a2),d2           ; Current age
        move.w  FX_ID(a2),d0            ; Sign selects the direction of travel
        bmi     .outward                ; An explosion grows with age
        move.w  FX_TTL(a2),d1           ; An arrival uses the remaining time
        sub.w   d2,d1                   ; Decrease spacing as the actor comes together
        bra     .spread
.outward:
        neg.w   d0                      ; Recover the positive image index
        move.w  FX_DX(a2),d1            ; Horizontal drift per tick
        muls.w  d2,d1                   ; Total travel since the burst
        add.w   d1,d4                   ; Move the grid centre
        move.w  FX_DY(a2),d1            ; Vertical drift per tick
        muls.w  d2,d1                   ; Multiply by the same age
        add.w   d1,d5                   ; Move the centre vertically
        move.w  d2,d1                   ; Begin with one age interval
        add.w   d2,d1                   ; Double it
        add.w   d2,d1                   ; Triple it for the faster outward motion
.spread:
        addq.w  #3,d1                   ; At zero spread use the normal threefold scale
        lea     .width(pc),a0           ; Look up original dimensions
        moveq   #0,d2                   ; Zero-extend a byte
        move.b  (a0,d0.w),d2            ; Width in source pixels
        lea     .height(pc),a0          ; Find the matching height
        moveq   #0,d3                   ; Prepare a positive height
        move.b  (a0,d0.w),d3            ; Read the height byte
        lea     .shard(pc),a0           ; Fragment sizes depend on the artwork
        moveq   #0,d6                   ; Prepare a positive width
        move.b  (a0,d0.w),d6            ; Read this image's shard size
        move.w  d6,FX_WIDTH(a2)         ; Save before reusing D6
        lsr.w   #1,d6                   ; Half a fragment
        sub.w   d6,d4                   ; Centre each run on its sample point
        mulu.w  d1,d2                   ; Scale overall width by the current spread
        addq.w  #2,d2                   ; Round before dividing
        divu.w  #5,d2                   ; Five columns across
        move.w  d2,d6                   ; Horizontal distance between cells
        mulu.w  d1,d3                   ; Scale overall height
        addq.w  #2,d3                   ; Round before dividing by four
        lsr.w   #2,d3                   ; Four rows down

; To centre four rows on the origin start one and a half spacings above it.
; For five columns start two spacings to the left. Reversing the horizontal
; step mirrors the whole grid without changing the colour table.
        move.w  d3,a5                   ; Keep the row step in A5
        add.w   d3,d5                   ; Move up one row
        lsr.w   #1,d3                   ; Half a row more
        add.w   d3,d5                   ; Top row is ready
        tst.w   FX_MIRROR(a2)           ; Reassembling a left-facing ship?
        beq     .forward                ; Normal order uses a positive step
        neg.w   d6                      ; Walk right to left
.forward:
        sub.w   d6,d4                   ; Back up two columns
        sub.w   d6,d4
        mulu.w  #20,d0                  ; Twenty colour bytes per template
        lea     fxColors,a4             ; Sampled colours from the first artwork frame
        adda.w  d0,a4                   ; Select this template's group
        move.w  FX_WIDTH(a2),d3         ; Get the logical fragment width
        add.w   d3,d3                   ; Begin computing its mask group
        subq.w  #4,d3                   ; Remove the first width step
        andi.w  #$fffc,d3               ; Round down to a group boundary
        lsl.w   #4,d3                   ; Offsets 0, 64, 128 or 192 select the width
        lea     fx_rows,a2              ; A2 can now address the row table
        moveq   #3,d7                   ; Four rows
.row:
        cmpi.w  #FIELD_H,d5             ; Is this height visible?
        bhs     .offscreen              ; Unsigned comparison catches negative Y too
        move.w  d5,d0                   ; Copy the height
        add.w   d0,d0                   ; Two bytes per entry
        move.w  (a2,d0.w),d0            ; Signed displacement from row 198
        adda.w  d0,a3                   ; Point at the selected plane row
        move.w  d0,-(sp)                ; Save the displacement to undo it later
        move.w  d7,-(sp)                ; Keep the outer row counter
        move.w  d4,-(sp)                ; And the starting X
        moveq   #4,d7                   ; Five columns per row
.pixel:
        moveq   #0,d2                   ; Prepare a positive colour index
        move.b  (a4)+,d2                ; Read this cell and advance even if clipped
        beq     .column                 ; Zero means a transparent sample
        cmpi.w  #VIEW_W,d4              ; Is X in the logical view?
        bhs     .column                 ; Skip off-screen cells
        move.w  d4,d0                   ; Copy X for the lookup
        lsl.w   #2,d0                   ; Four bytes per column
        lea     (a1,d0.w),a0            ; Address this column record
        move.w  (a0)+,d1                ; Word displacement for the destination
        move.w  (a0),d0                 ; Relative displacement for the aligned mask
        add.w   d3,d0                   ; Select this fragment's width
        move.l  (a1,d0.w),d0            ; Fetch both words of the mask
        lea     (a3,d1.w),a0            ; Find the destination at this X and Y
        btst    #0,d2                   ; Does the ink need plane zero?
        beq     .plane1
        or.l    d0,(a0)                 ; Combine the upper line
        or.l    d0,STRIDE(a0)           ; And the line directly below
.plane1:
        btst    #1,d2                   ; Check the next ink bit
        beq     .plane2
        or.l    d0,PLANE(a0)            ; Apply both lines in plane one
        or.l    d0,PLANE+STRIDE(a0)
.plane2:
        btst    #2,d2                   ; Does the ink use plane two?
        beq     .plane3
        or.l    d0,2*PLANE(a0)          ; Set the same pair of rows there
        or.l    d0,2*PLANE+STRIDE(a0)
.plane3:
        btst    #3,d2                   ; Check the high colour bit
        beq     .column                 ; No more planes
        or.l    d0,3*PLANE(a0)          ; Write the upper row in plane three
        or.l    d0,3*PLANE+STRIDE(a0)   ; Complete the second row
.column:
        add.w   d6,d4                   ; Move one column in the chosen direction
        dbra    d7,.pixel               ; Process all five samples
        move.w  (sp)+,d4                ; Reset X for the next row
        move.w  (sp)+,d7                ; Recover the outer count
        suba.w  (sp)+,a3                ; Return A3 to the common base row
        bra     .next
.offscreen:
        addq.l  #5,a4                   ; Skip five colours for a clipped row
.next:
        move.w  a5,d0                   ; Recover the row spacing
        sub.w   d0,d5                   ; Step down one row
        dbra    d7,.row                 ; Finish the four-row grid
.out:
        rts
.width:  dc.b    0,15,7,7,11,7,7,5,3,3,3  ; Original image widths by ID
.height: dc.b    0,6,8,8,4,7,7,4,8,3,3  ; Corresponding heights
.shard:  dc.b    0,9,4,4,7,4,4,3,2,2,2  ; Width of one coloured fragment
        even

fx_number:
        bsr     fx_local_x              ; Locate the score relative to the camera
        cmpi.w  #-56,d0                 ; Allow room for digits to the right of the origin
        blt     .out                    ; Entirely to the left
        cmpi.w  #VIEW_W,d0              ; Has the first digit gone past the right edge?
        bge     .out
        move.w  d0,d4                   ; Save the first digit's X
        move.w  FX_AGE(a2),d5           ; Time controls colour
        lsr.w   #1,d5                   ; Change phase every two ticks
        cmpi.w  #500,FX_ID(a2)          ; Which award should appear?
        beq     .rescue                 ; A rescue draws digits separately
        move.w  d5,d2                   ; Start the landing colour cycle
        addq.w  #COL_BLUE-1,d2          ; Begin at blue after the final increment
        andi.w  #7,d2                   ; Eight possible phases
        cmpi.w  #7,d2                   ; The last phase is dark
        beq     .out                    ; Skip the entire caption during that phase
        addq.w  #1,d2                   ; Convert the rest to inks 1 through 7
        lea     .landed(pc),a0          ; Use the unassisted landing amount
        move.w  FX_Y(a2),d1             ; Keep the effect's original height
        jmp     text                    ; Queue all three digits at once
.rescue:
        ; Highlight one digit of the rescue award in turn.
        andi.l  #$ffff,d5               ; Unsigned phase for division
        divu.w  #3,d5                   ; Cycle over three digits
        swap    d5                      ; Remainder is the highlighted position
        moveq   #0,d6                   ; Begin with the hundreds digit
.digit:
        lea     .zero(pc),a0            ; Both trailing digits are zero
        moveq   #COL_BLUE,d2            ; Default colour of the zeros
        tst.w   d6                      ; Is this the leading digit?
        bne     .highlight              ; Otherwise check for a highlight
        lea     .five(pc),a0            ; Choose the five
        cmpi.w  #2,FX_AGE(a2)           ; On its first tick leave it blue
        blo     .draw
        moveq   #COL_RED,d2             ; Normally the five is red
.highlight:
        cmp.w   d5,d6                   ; Is this the highlighted position?
        bne     .draw
        moveq   #COL_YELLOW,d2          ; Brighten just this digit
.draw:
        move.w  d4,d0                   ; Current centre X
        move.w  FX_Y(a2),d1             ; All three share a height
        jsr     text                    ; Queue one letter
        addi.w  #17,d4                  ; Advance by the normal character spacing
        addq.w  #1,d6                   ; Next position
        cmpi.w  #3,d6                   ; Have we drawn 500?
        blo     .digit                  ; Continue through the second zero
.out:
        rts
.landed: dc.b   "250",0                 ; Safe landing award
.zero:   dc.b   "0",0                   ; Shared by the last two positions
.five:   dc.b   "5",0                   ; Leading digit for a rescue

fx_player_name:
        bsr     match_name              ; Get the active pilot's name
        move.w  #240,d1                 ; Middle of the screen
        moveq   #COL_YELLOW,d2          ; Start in yellow
        cmpi.w  #52,FX_AGE(a2)          ; Near the end of the announcement?
        blo     .draw                   ; Keep the opening colour
        moveq   #COL_RED,d2             ; Switch to red for the final ticks
.draw:
        jmp     centered                ; Queue a centred caption

; The 24 spokes and four rings use 2.5 * r * (cos,sin) in Q6 at 15
; degree intervals. Each particle adds a repeatable offset of 0..127/64
; per axis before integration, matching the spread of WCExplosionFX.
; Recreate each particle from its direction, the saved seed and the age.
; Starting from the same seed on every picture gives each spark a consistent
; path even if we skipped an intervening picture.
fx_burst:
        bsr     fx_local_x              ; Locate the explosion on the current screen
        move.w  d0,d5                   ; Keep centre X
        move.w  FX_Y(a2),d6             ; And centre Y
        move.w  FX_AGE(a2),d4           ; Elapsed ticks for all sparks
        moveq   #8,d1                   ; Start with the largest fragments
        cmpi.w  #23,d4                  ; First shrink at age 23
        blo     .size                   ; Keep this size until then
        moveq   #6,d1                   ; Middle size
        cmpi.w  #37,d4                  ; Second shrink at age 37
        blo     .size
        moveq   #4,d1                   ; Smallest late sparks
.size:
        lsr.w   #1,d1                   ; Half the size gives the physical width
        sub.w   d1,d5                   ; Shift left to centre the painted run
        subq.w  #1,d1                   ; Widths 2 through 4 use groups 1 through 3
        lsl.w   #6,d1                   ; Each group holds sixteen four-byte masks
        move.w  d1,-(sp)                ; Keep the chosen group on the stack
        lea     fx_rays(pc),a4          ; First radial velocity pair
        moveq   #95,d7                  ; 24 directions times four speeds
        move.w  FX_DX(a2),a5            ; Recover the starting seed
        lea     fx_rows,a2              ; Reuse A2 for row offsets
.ray:
        move.w  a5,d3                   ; Current pattern state
        mulu.w  #25173,d3               ; Advance the local 16-bit sequence
        addi.w  #13849,d3               ; Add the constant in the low word
        move.w  d3,a5                   ; Save this roll for the next particle
        move.w  d3,d0                   ; Copy it for horizontal variation
        andi.w  #127,d0                 ; Take seven bits of jitter
        add.w   (a4)+,d0                ; Add the spoke's horizontal velocity
        muls.w  d4,d0                   ; Distance after this many ticks
        asr.l   #6,d0                   ; Arithmetic shift removes the six fractional bits
        add.w   d5,d0                   ; Final logical X
        move.w  d3,d1                   ; Use the other byte for vertical variation
        lsr.w   #8,d1                   ; Bring it down
        andi.w  #127,d1                 ; Keep another seven bits
        add.w   (a4)+,d1                ; Add the signed vertical velocity
        muls.w  d4,d1                   ; Travel over the same time
        asr.l   #6,d1                   ; Convert from sixty-fourths
        add.w   d6,d1                   ; Final logical Y
        cmpi.w  #FIELD_H,d1             ; Inside the playfield?
        bhs     .next                   ; Reject either vertical edge
        cmpi.w  #VIEW_W,d0              ; Check X too
        bhs     .next                   ; Skip particles outside the view
        add.w   d1,d1                   ; Word index for height
        move.w  (a2,d1.w),d1            ; Byte offset relative to row 198
        lsl.w   #2,d0                   ; Four bytes per column
        lea     (a1,d0.w),a0            ; Read the column pair
        add.w   (a0)+,d1                ; Combine the column and row displacements
        move.w  (a0),d0                 ; Mask offset for this alignment
        add.w   (sp),d0                 ; Choose the current spark size
        move.l  (a1,d0.w),d0            ; Read the two-word mask
        lea     (a3,d1.w),a0            ; Start at the selected screen word
        or.l    d0,PLANE(a0)            ; All sparks include plane one
        or.l    d0,PLANE+STRIDE(a0)     ; Repeat on the second row
        cmpi.w  #30,d4                  ; Is the bright phase over?
        bhs     .next                   ; Later sparks keep only the yellow contribution
        or.l    d0,(a0)                 ; Add plane zero on both rows
        or.l    d0,STRIDE(a0)
        or.l    d0,2*PLANE(a0)          ; Add plane two as well to make white
        or.l    d0,2*PLANE+STRIDE(a0)
.next:
        dbra    d7,.ray                 ; Draw the next ray and radius
        addq.l  #2,sp                   ; Remove the saved width
        rts

; Each row gives four (X,Y) velocities along one ray. Divide by 64 to read
; them in units per tick. The first row moves right by 2.5, 5, 7.5 and 10
; units. A quarter turn later the same four speeds point up.
fx_rays:
        dc.w    160,0,320,0,480,0,640,0  ; Zero degrees, straight right
        dc.w    155,41,309,83,464,124,618,166
        dc.w    139,80,277,160,416,240,554,320
        dc.w    113,113,226,226,339,339,453,453
        dc.w    80,139,160,277,240,416,320,554
        dc.w    41,155,83,309,124,464,166,618
        dc.w    0,160,0,320,0,480,0,640  ; Ninety degrees, straight up
        dc.w    -41,155,-83,309,-124,464,-166,618
        dc.w    -80,139,-160,277,-240,416,-320,554
        dc.w    -113,113,-226,226,-339,339,-453,453
        dc.w    -139,80,-277,160,-416,240,-554,320
        dc.w    -155,41,-309,83,-464,124,-618,166
        dc.w    -160,0,-320,0,-480,0,-640,0  ; Half a turn, straight left
        dc.w    -155,-41,-309,-83,-464,-124,-618,-166
        dc.w    -139,-80,-277,-160,-416,-240,-554,-320
        dc.w    -113,-113,-226,-226,-339,-339,-453,-453
        dc.w    -80,-139,-160,-277,-240,-416,-320,-554
        dc.w    -41,-155,-83,-309,-124,-464,-166,-618
        dc.w    0,-160,0,-320,0,-480,0,-640  ; Three quarters of a turn, straight down
        dc.w    41,-155,83,-309,124,-464,166,-618
        dc.w    80,-139,160,-277,240,-416,320,-554
        dc.w    113,-113,226,-226,339,-339,453,-453
        dc.w    139,-80,277,-160,416,-240,554,-320
        dc.w    155,-41,309,-83,464,-124,618,-166

; The camera offset repeats every viewport. Put all seven possible
; velocity products on the stack once for the whole 256-piece burst.
fx_rocks:
        move.w  FX_AGE(a2),d5           ; Ticks since the planet broke up
        cmpi.w  #95,d5                  ; All fragments have faded by age 96
        bhi     .out                    ; Skip the remaining invisible part of the lifetime
        move.w  FX_X(a2),d6             ; Original left edge in world units
        lea     heights,a4              ; Whole-unit terrain heights
        adda.w  d6,a4                   ; Start sampling at that world X
        sub.w   camera,d6               ; Relative to the current camera
        bpl     .positive               ; Use a positive distance
        addi.w  #WORLD_W,d6             ; Wrap through the world seam
.positive:
        andi.l  #$ffff,d6               ; Zero-extend for DIVU
        divu.w  #VIEW_W,d6              ; Repeat every screen width
        swap    d6                      ; Take the remainder
        cmpi.w  #VIEW_W/2,d6            ; Choose the nearer half of the view
        blo     .setup                  ; Keep offsets below 384
        subi.w  #VIEW_W,d6              ; Otherwise begin with a negative offset
.setup:
        lea     fx_scatter,a5           ; Start of the repeating pattern
        adda.w  FX_DX(a2),a5            ; Advance to the saved random phase
        lea     fx_rows,a2              ; Common vertical projection
        move.w  d5,d0                   ; Begin forming the travel distances
        add.w   d0,d0                   ; Twice the age
        add.w   d5,d0                   ; Three times the age
        moveq   #6,d7                   ; Seven speeds from +3 down to -3
.product:
        move.w  d0,-(sp)                ; Push one signed distance
        sub.w   d5,d0                   ; Next speed is one unit slower

; The stack grows downwards. After the last push offset zero holds -3 times
; age, offset 6 holds zero and offset 12 holds +3 times age. Each scatter
; record contains two of these byte offsets.
        dbra    d7,.product             ; Fill all seven words
        move.w  #255,d7                 ; One piece every three units across 768
        move.w  d5,d4                   ; Use age to turn the fragments
        lsl.w   #5,d4                   ; Move age bit 2 into bit 7
        andi.w  #128,d4                 ; Alternate width groups every four ticks
.rock:
        cmp.b   4(a5),d5                ; Compare age with this piece's fade time
        bhi     .next                   ; Its lifetime has passed
        moveq   #0,d1                   ; Make a positive height
        move.b  (a4),d1                 ; Sample the original terrain
        move.w  2(a5),d0                ; Index for vertical travel
        add.w   (sp,d0.w),d1            ; Add the precomputed vertical distance
        cmpi.w  #FIELD_H,d1             ; Check the playfield limits
        bhs     .next                   ; Skip a piece above or below
        move.w  (a5),d0                 ; Index for horizontal travel
        move.w  (sp,d0.w),d0            ; Fetch that distance from the stack
        add.w   d6,d0                   ; Add this fragment's starting X
        bpl     .wrap                   ; Check the right edge if positive
        addi.w  #VIEW_W,d0              ; Bring a negative X back from the left
        bra     .draw
.wrap:
        cmpi.w  #VIEW_W,d0              ; Past the right edge?
        blo     .draw
        subi.w  #VIEW_W,d0              ; Wrap by one view width
.draw:
        add.w   d1,d1                   ; Word offset for Y
        move.w  (a2,d1.w),d1            ; Row displacement
        lsl.w   #2,d0                   ; Index a four-byte column
        lea     (a1,d0.w),a0            ; Find the X entry
        add.w   (a0)+,d1                ; Add the offset along the row
        move.w  (a0),d0                 ; Get the aligned mask index
        moveq   #0,d2                   ; Clear unused bits
        move.b  5(a5),d2                ; Read the initial width phase
        eor.w   d4,d2                   ; Flip the phase as the rock spins
        add.w   d2,d0                   ; Select a two- or four-pixel mask
        move.l  (a1,d0.w),d0            ; Read the mask
        lea     (a3,d1.w),a0            ; Locate the destination word
        or.l    d0,3*PLANE(a0)          ; Use plane three for the brown ridge ink
        or.l    d0,3*PLANE+STRIDE(a0)   ; Give the fragment its second line
.next:
        addq.w  #3,d6                   ; Next starting X is three units farther along
        addq.l  #3,a4                   ; Sample the corresponding ridge byte
        cmpa.l  #heights+WORLD_W,a4     ; Reached the world seam?
        blo     .step                   ; Keep going in the same copy
        suba.w  #WORLD_W,a4             ; Return to the first terrain bytes
.step:
        addq.l  #6,a5                   ; Next scatter description
        dbra    d7,.rock                ; Process all 256 fragments
        lea     14(sp),sp               ; Drop the seven precomputed distances
.out:
        rts

; Two copies remove the per-particle wrap test at any starting index.
; Signed speed plus three, in word steps. Last bytes set fade and spin.
fx_scatter:
        rept    2                       ; Emit the same sequence twice
fx_j    set     113                     ; Restart with the same seed in each copy
        rept    256                     ; One description per piece
fx_j    set     (fx_j*25173+13849)&65535  ; Generate the next 16-bit value at assembly time
        dc.w    2*((fx_j*7)>>16),2+2*(((fx_j&4095)*5)>>12)  ; Stack offsets for X speeds -3..3 and Y speeds -2..2
        ; Keep fade order independent of horizontal speed.
        dc.b    46+(((fx_j&255)*50)>>8),64+((fx_j>>5)&128)  ; Fade age and starting width group
        endr
        endr

        section vars,bss
fx_count:       ds.w    1               ; Number of live effects
fx_overflow:    ds.w    1               ; Latched capacity error
fx_list:        ds.b    FX_MAX*FX_SIZE  ; Persistent burst descriptions
fx_picture:     ds.b    FX_MAX*FX_SIZE  ; Copies needed to paint this tick
fx_end:         ds.l    1               ; First byte beyond the current drawing batch
