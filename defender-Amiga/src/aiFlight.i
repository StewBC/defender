; Fixed-point enemy flight. Projectiles, pursuit and formation coordinates
; stay in world space and only wrap when committed to the actor record.

; Change pose once per three frames (pod and baiter both have three).
ai_three:
        tst.w   ai_mod3                 ; Use the phase shared by the whole actor pass
        bne.s   .out                    ; Hold the image between changes
        addq.w  #1,A_POSE(a2)           ; Next animation pose
        cmpi.w  #3,A_POSE(a2)           ; Three poses numbered 0 through 2
        blo.s   .out                    ; Still inside the sequence
        clr.w   A_POSE(a2)              ; Wrap to the first image
.out:
        rts

; The mutant chases the pilot directly at close range. Farther away it wanders
; vertically while closing the horizontal gap. Keep the animation on its own
; clock so a change of course never restarts it.
ai_mutant:
        subq.w  #1,A_ANIM(a2)           ; Count down to the next shape
        bpl.s   .target                 ; Keep chasing even on a held frame
        move.w  #1,A_ANIM(a2)           ; Change every other tick
        move.w  A_FRAME(a2),d0          ; Read the ten-step animation counter
        addq.w  #1,d0                   ; Advance one step
        cmpi.w  #10,d0                  ; Wrap after step nine
        blo.s   .frame
        moveq   #0,d0                   ; Back to the start
.frame:
        move.w  d0,A_FRAME(a2)          ; Remember the step before selecting an image
        lsr.w   #1,d0                   ; Divide by two, shifting the odd bit into carry
        bcs.s   .pose                   ; Odd steps use the quotient
        moveq   #0,d0                   ; Even steps return to the first image
.pose:
        move.w  d0,A_POSE(a2)           ; Store the visible pose
.target:
        ; Unlike the other pursuers, preserve the sign at exactly half
        ; a world (nearest-even remainder of two wrapped coordinates).
        move.l  world_x,d4              ; Begin with the ship's position
        sub.l   A_X(a2),d4              ; Signed X distance to the ship
        cmpi.l  #AI_HALF,d4             ; More than half a world to the right?
        ble.s   .left                   ; Check the other end too
        subi.l  #AI_WORLD,d4            ; Approach across the left seam
        bra.s   .aim
.left:
        cmpi.l  #-AI_HALF,d4            ; More than halfway to the left?
        bge.s   .aim                    ; Keep an exact tie
        addi.l  #AI_WORLD,d4            ; Approach across the right seam
.aim:
        move.l  A_Y(a2),d5              ; D5 will hold the new height
        move.l  d4,d0                   ; Preserve the original horizontal distance
        addi.l  #30*AI_ONE,d0           ; Map -30 through 30 to 0 through 60
        cmpi.l  #60*AI_ONE,d0           ; Unsigned comparison covers both ends
        bhi.s   .far                    ; Outside this band use the wandering path
        move.l  player_y,d0             ; Otherwise aim straight at the ship
        sub.l   d5,d0                   ; Find the vertical separation
        bsr.s   .limit                  ; Clamp the step to five units either way
        add.l   d0,d5                   ; Move towards the player's height
        bra.s   .x                      ; Skip the random variation
.far:
        cmp.l   player_y,d5             ; Is the mutant below the ship?
        bge.s   .down                   ; At or above it, step down
        addi.l  #AI_ONE,d5              ; Otherwise rise one unit
        bra.s   .random
.down:
        subi.l  #AI_ONE,d5              ; Drop one unit
.random:
        moveq   #3,d0                   ; Three possible variations
        jsr     uniform                 ; Roll 0, 1 or 2
        subq.w  #1,d0                   ; Centre the roll on zero
        muls    #5,d0                   ; Choose -5, 0 or +5
        swap    d0                      ; Put the step in the whole word
        clr.w   d0                      ; Clear the fractional part
        add.l   d0,d5                   ; Add it to the one-unit drift
        cmpi.l  #8*AI_ONE,d5            ; Below the bottom margin?
        bge.s   .top                    ; If inside, check the top
        move.l  #(FIELD_H-8)*AI_ONE,d5  ; Reappear eight units below the ceiling
        bra.s   .x
.top:
        cmpi.l  #(FIELD_H-8)*AI_ONE,d5  ; Past the top margin?
        ble.s   .x                      ; Keep a height within the band
        move.l  #8*AI_ONE,d5            ; Reappear near the bottom
.x:
        move.l  d5,A_Y(a2)              ; Store the new height
        move.l  d4,d0                   ; Reuse the signed X error
        bsr.s   .limit                  ; Limit horizontal travel too
        add.l   A_X(a2),d0              ; Advance the old world X
        bsr     ai_wrap                 ; Allow a seam crossing
        move.l  d0,A_X(a2)              ; Save the new position
        moveq   #SND_MUTANTSHOOT,d6     ; Select this enemy's firing sound
        bra.s   ai_may_fire             ; Share the shooting test with baiters
.limit:
        cmpi.l  #5*AI_ONE,d0            ; Is the step above +5?
        ble.s   .min                    ; Check the negative end
        move.l  #5*AI_ONE,d0            ; Limit positive movement
.min:
        cmpi.l  #-5*AI_ONE,d0           ; Is the step below -5?
        bge.s   .done                   ; Keep the requested displacement
        move.l  #-5*AI_ONE,d0           ; Limit negative movement
.done:
        rts

; A shooting delay advances only on visible ticks. Return screen X and
; carry directly to the draw pass to avoid testing visibility twice.
ai_may_fire:
        bsr     ai_visible              ; Test once for both fire and drawing
        bcc.s   .done                   ; Off-screen actors hold their shot timer
        subq.w  #1,A_SHOOT(a2)          ; Advance the timer only while visible
        bmi.s   .fire                   ; Negative means a shot is due
        ori     #1,ccr                  ; Restore carry after SUBQ so the caller draws this actor
.done:
        rts
.fire:
        move.w  d6,d0                   ; Pass the sound selected by the caller
        bsr     ai_shoot                ; Aim and add a pending shot
        bra     ai_visible              ; Recover screen X and carry after the call

; Scatter loses 1/50 of its instantaneous velocity each tick. Both
; components remain within +/-10, so DIVS cannot overflow.
ai_drag:
        move.l  (a0),d0                 ; Read one signed component via A0
        bmi.s   .negative               ; Choose rounding according to its sign
        addi.l  #25,d0                  ; Half the divisor rounds positive values
        bra.s   .divide
.negative:
        subi.l  #25,d0                  ; Round negative values symmetrically
.divide:
        divs    #50,d0                  ; Signed quotient in the low word
        ext.l   d0                      ; Extend the sign and discard the remainder
        sub.l   d0,(a0)                 ; Subtract the small loss from the original velocity
        rts

; When a pod splits, the eight children start with independent velocities.
; Move first and reduce each velocity afterwards. After 23 steps the same
; slots switch to controlled pursuit.
ai_scatter:
        move.l  A_VX(a2),d0             ; Horizontal scatter speed
        add.l   d0,A_X(a2)              ; Advance before applying drag
        move.l  A_VY(a2),d0             ; Vertical scatter speed
        add.l   d0,A_Y(a2)              ; Move away from the shell
        lea     A_VX(a2),a0             ; Point at horizontal velocity
        bsr.s   ai_drag                 ; Reduce X speed
        addq.l  #4,a0                   ; Y speed is the adjacent long
        bsr.s   ai_drag                 ; Apply identical drag there
        addq.w  #1,A_TIMER(a2)          ; Count free-flight steps
        cmpi.w  #23,A_TIMER(a2)         ; Has the scatter phase ended?
        blo     ai_swarm_moved          ; Otherwise just handle boundaries and firing
        clr.w   A_TIMER(a2)             ; The hunter will refresh its target on its first tick
        move.w  #384,d0                 ; Half a screen of horizontal variation
        jsr     uniform                 ; Choose 0 through 383
        move.w  d0,A_TX(a2)             ; Store whole units above the fractional word
        move.w  #240,d0                 ; Choose a separate vertical offset
        jsr     uniform
        move.w  d0,A_TY(a2)             ; Initial separation from the player's height
        move.w  #1,A_STATE(a2)          ; State one takes the pursuit path next time
        bra     ai_swarm_moved          ; Finish this last scatter tick normally

; Aim beyond the player horizontally. The vertical offset keeps the group
; spread out at first, then shrinks by a tenth each time the target changes.
ai_hunter:
        subq.w  #1,A_TIMER(a2)          ; Is a new aim point due?
        bpl.s   .target                 ; Keep the offsets between changes
        move.w  #30,A_TIMER(a2)         ; Wait thirty more full ticks
        move.w  #384,d0                 ; Choose another horizontal overshoot
        jsr     uniform
        move.w  d0,A_TX(a2)             ; Replace the whole X offset
        ; Round target.y * 9 / 10. The largest dividend is 239 << 16.
        move.l  A_TY(a2),d0             ; Take the old vertical gap in 16.16
        ; 65536 = 6553*10 + 6. The low quotient always fits a word.
        moveq   #0,d1                   ; Prepare the small part of the division

; For an offset H*65536 + L, one tenth is H*6553 plus (6*H + L)/10. We
; subtract this tenth, so adding 4 before division rounds a halfway case up in
; the retained nine tenths.
        move.w  d0,d1                   ; Start with the low word L
        addq.l  #4,d1                   ; Apply the rounding bias
        moveq   #0,d2                   ; Clear the upper bits
        move.w  A_TY(a2),d2             ; Read the integer part H
        move.l  d2,d3                   ; Keep H for both calculations
        mulu    #6553,d3                ; Main part of the tenth
        add.w   d2,d2                   ; Compute 2H
        add.l   d2,d1                   ; Add it to the small numerator
        add.w   d2,d2                   ; Double again to 4H
        add.l   d2,d1                   ; Together the two additions give 6H
        divu    #10,d1                  ; Finish the small quotient
        andi.l  #65535,d1               ; Drop the remainder
        sub.l   d3,d0                   ; Subtract the main part
        sub.l   d1,d0                   ; Then subtract the correction
        move.l  d0,A_TY(a2)             ; Save the closer height offset
.target:
        move.l  world_x,d4              ; Ship's wrapped X
        sub.l   A_X(a2),d4              ; Distance from this swarmer
        bmi.s   .other                  ; Handle negative distance separately
        cmpi.l  #AI_HALF,d4             ; At least halfway to the right?
        blo.s   .right                  ; A short positive gap stays positive
        subi.l  #AI_WORLD,d4            ; Take the route across the left seam
        bra.s   .left                   ; Aim beyond the ship to the left
.other:
        cmpi.l  #-AI_HALF,d4            ; More than halfway left?
        bge.s   .left                   ; Keep a short negative route
        addi.l  #AI_WORLD,d4            ; Use the right seam instead
.right:
        add.l   A_TX(a2),d4             ; Add overshoot for a rightward chase
        bra.s   .y
.left:
        sub.l   A_TX(a2),d4             ; Subtract it for a leftward chase
.y:
        move.l  player_y,d5             ; Player's height
        sub.l   A_Y(a2),d5              ; Signed distance up to the pilot
        bmi.s   .above                  ; Is the swarmer above the player?
        sub.l   A_TY(a2),d5             ; Aim below the ship from underneath
        bra.s   .timestep
.above:
        add.l   A_TY(a2),d5             ; Aim above the ship from overhead
.timestep:
        move.l  A_VX(a2),d6             ; Take the existing horizontal slope
        bmi.s   .negative               ; Already travelling left?
        beq     ai_slow                 ; At rest use the normal swarmer curve
        cmpi.l  #600*AI_ONE,d6          ; Check the positive speed limit
        ble.s   .positive
        move.l  #600*AI_ONE,d6          ; Cap positive speed at 600
.positive:
        tst.w   direction               ; Compare travel with the player's facing
        bmi     ai_reverse              ; Use the other curve when opposed
        bra     ai_slow                 ; Otherwise stay on the normal curve
.negative:
        tst.w   direction               ; Moving left, check the opposite facing
        bpl     ai_reverse              ; Ship points right
        bra     ai_slow                 ; Both point left

; Baiters aim half a screen past the pilot and directly at the pilot's height.
; Use the faster response except when the direction of travel opposes the
; ship's facing.
ai_baiter:
        bsr     ai_three                ; Advance the three-pose cycle
        bsr     ai_dx                   ; Shortest signed horizontal gap
        move.l  #384*AI_ONE,d4          ; Fixed overshoot of half a view
        tst.l   d0                      ; Which way is the ship from here?
        bpl.s   .right                  ; To the right, keep the positive offset
        neg.l   d4                      ; To the left, reverse the offset
.right:
        add.l   d0,d4                   ; D4 is the horizontal error
        move.l  player_y,d5             ; No vertical overshoot
        sub.l   A_Y(a2),d5              ; D5 is the vertical error
        move.l  A_VX(a2),d6             ; Read horizontal speed
        bmi.s   .negative               ; Choose based on the direction of travel
        beq     ai_fast                 ; Start from rest with the fast curve
        cmpi.l  #800*AI_ONE,d6          ; Limit the positive component
        ble.s   .positive
        move.l  #800*AI_ONE,d6          ; Use at most 800 here
.positive:
        tst.w   direction               ; Which way is the ship pointing?
        bmi     ai_reverse              ; Rightward motion against a left-facing ship
        bra     ai_fast                 ; Normal baiter step
.negative:
        tst.w   direction               ; For leftward motion check for a right-facing ship
        bpl     ai_reverse              ; Use the shared reversal step
        bra     ai_fast                 ; Otherwise use direct multiplication

; Expanding WCGlobals' cubic with e=goal-pos and c=current speed gives
;    pos += t*t*(3-2*t)*e + t*(1-t)^2*c
;    c   += 6*t*(1-t)*e - t*(4-3*t)*c
; For the uncommon .048 baiter step use direct multiplication. For each
; coefficient take the largest binary scale fitting a signed word.
; Compute the high and low limbs separately, with a common shift afterwards.
; Operands are signed 16.16. Only the low limb is unsigned.

; Macro arguments give the input, output, coefficient and final right shift.
; The low word in a fixed-point number is a positive fraction even when the
; whole number is negative.
ai_product macro                        ; Generate one scaled product
        move.l  \1,d2                   ; Copy the low part into scratch
        mulu    #\3,d2                  ; Unsigned fraction times coefficient
        clr.w   d2                      ; Keep the part above the binary point
        swap    d2                      ; Bring that part down
        move.l  \1,\2                   ; Take a second copy of the original
        swap    \2                      ; Expose its signed integer word
        muls    #\3,\2                  ; Multiply with sign
        add.l   d2,\2                   ; Combine the contributions
        ifne    \4                      ; Is any scale adjustment needed?
        asr.l   #\4,\2                  ; Preserve the sign as we divide by a power of two
        endc
        endm

; d4 or d5 = axis error, d6 = speed. Coefficient, shift pairs follow.
ai_axis macro                           ; Generate the two updates for one axis
        ai_product \1,d0,\2,\3          ; Position change due to error
        ai_product d6,d1,\4,\5          ; Position change due to existing speed
        add.l   d1,d0                   ; Add the two terms
        add.l   d0,(a0)                 ; Advance the position at A0
        ai_product \1,d0,\6,\7          ; Slope change due to error
        ai_product d6,d1,\8,\9          ; Damping due to existing speed
        sub.l   d1,d0                   ; Subtract damping
        add.l   d6,d0                   ; Apply the change to the old slope
        move.l  d0,8(a0)                ; Velocity is eight bytes after position
        endm

; Many swarmers can be chasing at once. Save repeated multiplies by tabulating
; the effect of each part of a number on both position and speed. A single
; entry has two longs. For each operand we need 512 high entries, 512 middle
; entries and 256 low entries, or 10240 bytes.
; Build a set for each of the two swarmer time steps. Each 64-bit sum
; carries 32 extra bits below the long we store. Each stored long still
; has four guard bits so the flight code can add the contributions
; together before rounding back to 16.16.
ais_init:
        tst.w   ai_tables_ready         ; Have the products already been built?
        bne.s   .return                 ; Reuse the same tables next life
        movem.l d4-d7/a2,-(sp)
        lea     ai_tables,a0            ; First free output byte
        lea     ai_steps(pc),a1         ; Read starting values and increments
.next:
        move.w  (a1)+,d0                ; Byte length of the next group
        beq.s   .done                   ; A zero length ends the description
        lea     (a0,d0.w),a2            ; Stop address for the fill loop
        movem.l (a1)+,d0-d7             ; Two accumulator pairs followed by their increments
.fill:
        move.l  d0,(a0)+                ; High long of the position contribution
        move.l  d2,(a0)+                ; High long of the velocity contribution
        add.l   d5,d1                   ; Advance the low part of the first accumulator
        addx.l  d4,d0                   ; ADDX includes its carry in the high part
        add.l   d7,d3                   ; Repeat for the velocity accumulator
        addx.l  d6,d2                   ; Propagate the second carry separately
        cmpa.l  a2,a0                   ; Reached the end of this group?
        blo.s   .fill                   ; Emit another pair
        bra.s   .next                   ; Load the next set of increments
.done:
        move.w  #1,ai_tables_ready      ; Future calls can return immediately
        movem.l (sp)+,d4-d7/a2
.return:
        rts

; For each group, initial and incremental Q12.52 pairs. The top group
; is signed, so split it into non-negative and negative halves.
; For a cubic coefficient k the record for bits [i..j] contains
;   byte length = 8 * count,   increment = round(k * 2^(i+36)),
;   initial = round(first_index * k * 2^(i+36)) + 2^31.
; Indices are [21..29] signed, [12..20], [4..11] of a 16.16 input
; rounded to 1/4096. Error and velocity stay within +/-8192 because
; |target-x| <= 3456 and all three slope recurrences damp their input.
ai_steps:
        ; t = 0.01, error
        dc.w    2048                    ; High group, values 0 through 255
        dc.l    $00000000,$80000000,$00000000,$80000000  ; Both accumulators start with the rounding bias
        dc.l    $0000270f,$3882278d,$001e69ad,$42c3c9ef  ; Per-entry change in position and velocity
        dc.w    2048                    ; High group, signed values -256 through -1
        dc.l    $ffd8f0c7,$fdd872f3,$e19652bd,$bc361134  ; Start at the negative extreme
        dc.l    $0000270f,$3882278d,$001e69ad,$42c3c9ef  ; Use the same step as the positive half
        dc.w    4096                    ; All 512 middle groups
        dc.l    $00000000,$80000000,$00000000,$80000000  ; Zero input plus the rounding bias
        dc.l    $00000013,$879c4114,$00000f34,$d6a161e5  ; Step between middle entries
        dc.w    2048                    ; 256 low entries
        dc.l    $00000000,$80000000,$00000000,$80000000  ; Same initial half-step
        dc.l    $00000000,$13879c41,$0000000f,$34d6a162  ; Smallest contribution to position and speed
        ; t = 0.01, speed
        dc.w    2048                    ; Next operand is velocity rather than error
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $000504a2,$fcefaa47,$ffebac71,$0cb295ea
        dc.w    2048                    ; Negative half of the high group
        dc.l    $fafb5d03,$9055b899,$14538ef3,$cd6a161e
        dc.l    $000504a2,$fcefaa47,$ffebac71,$0cb295ea
        dc.w    4096                    ; Middle bits of velocity
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00000282,$517e77d5,$fffff5d6,$3886594b
        dc.w    2048                    ; Low bits of velocity
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00000002,$82517e78,$fffffff5,$d6388659
        ; t = 0.026, error
        dc.w    2048                    ; Reversal curve, high bits of error
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00010534,$e1f8c7c1,$004dcb9a,$9da597d5
        dc.w    2048                    ; Signed negative half
        dc.l    $fefacb1e,$87383ec7,$b2346562,$da682b63
        dc.l    $00010534,$e1f8c7c1,$004dcb9a,$9da597d5
        dc.w    4096                    ; Middle bits
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00000082,$9a70fc64,$000026e5,$cd4ed2cc
        dc.w    2048                    ; Low bits
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00000000,$829a70fc,$00000026,$e5cd4ed3
        ; t = 0.026, speed
        dc.w    2048                    ; Reversal curve, high bits of velocity
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $000ca0f7,$648395d5,$ffcbca53,$75c8d9f9
        dc.w    2048                    ; Signed negative half
        dc.l    $f35f089b,$fc6a2b39,$3435ac8a,$b72606fb
        dc.l    $000ca0f7,$648395d5,$ffcbca53,$75c8d9f9
        dc.w    4096                    ; Middle bits
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00000650,$7bb241cb,$ffffe5e5,$29bae46d
        dc.w    2048                    ; Low bits
        dc.l    $00000000,$80000000,$00000000,$80000000
        dc.l    $00000006,$507bb242,$ffffffe5,$e529bae4
        dc.w    0                       ; End marker for ais_init

; Extract an eight-byte table offset from each group. Bits 4 through 11 select
; the low table at +8192, bits 21 through 29 the high table at +0, and bits 12
; through 20 the middle table at +4096. The first operand starts D1 and D2.
; The second adds to them.
ai_term macro                           ; This macro consumes its input register
        addq.l  #8,\1                   ; Round before discarding four low bits
        move.w  \1,d0                   ; Copy the fractional word
        lsr.w   #1,d0                   ; Move bit 4 to offset bit 3
        andi.w  #$7f8,d0                ; Keep eight index bits times eight bytes
        lea     (a0,d0.w),a1            ; Address the selected pair relative to its group
        ifeq    \2                      ; Is this the first operand?
        move.l  8192(a1),d1             ; Initialise the position change
        move.l  8196(a1),d2             ; Initialise the speed change
        else                            ; Second operand already has running sums
        add.l   8192(a1),d1             ; Add to position change
        add.l   8196(a1),d2             ; Add to speed change
        endc
        swap    \1                      ; Exchange halves to bring the high group down
        move.w  \1,d0                   ; Copy the new low word
        lsr.w   #2,d0                   ; Original bit 21 now lands at bit 3
        andi.w  #$ff8,d0                ; Mask a nine-bit index scaled by eight
        add.l   (a0,d0.w),d1            ; Accumulate the high position term
        add.l   4(a0,d0.w),d2           ; The velocity term is four bytes farther on
        rol.l   #7,\1                   ; Rotate the middle group across the word boundary
        andi.w  #$ff8,\1                ; Keep its nine bits in the same offset positions
        lea     (a0,\1.w),a1            ; Address this pair of contributions
        add.l   4096(a1),d1             ; Add the middle position term
        add.l   4100(a1),d2             ; And the middle speed term
        endm
ai_lookup macro                         ; Combine error and velocity for one axis
        ai_term \1,0                    ; Start with the three error contributions
        lea     10240(a0),a0            ; Advance to the matching velocity table
        move.l  d6,d3                   ; Keep D6 intact while extracting groups
        ai_term d3,1                    ; Add the three velocity contributions
        addq.l  #8,d1                   ; Half a unit in the four guard bits
        asr.l   #4,d1                   ; Round the position change back to 16.16
        add.l   d1,\2(a2)               ; Update X or Y in the actor
        addq.l  #8,d2                   ; Round the slope change too
        asr.l   #4,d2                   ; Arithmetic shift keeps the sign
        add.l   d6,d2                   ; Add the old velocity
        move.l  d2,(\2+8)(a2)           ; Store beside the matching coordinate
        endm

ai_slow:
        lea     ai_tables,a0            ; First pair of tables uses t = .01
        bra.s   ai_pair                 ; Use the common two-axis calculation
ai_reverse:
        lea     ai_tables+10240*2,a0    ; Skip both tables to t = .026
ai_pair:
        ai_lookup d4,A_X                ; Update horizontal position and velocity
        move.l  A_VY(a2),d6             ; Take the old vertical slope
        lea     -10240(a0),a0           ; Reset from speed table to error table
        ai_lookup d5,A_Y                ; Update vertical position and velocity
        cmpi.w  #DB_SWARMER,A_ID(a2)    ; Which kind of pursuer called us?
        beq     ai_swarm_moved          ; Swarmers also wrap vertically
        bra     ai_baiter_moved         ; Baiters only wrap X
ai_fast:
        movea.l a2,a0                   ; Point A0 at A_X
        ai_axis d4,28063,6,22808,3,17968,0,24260,1  ; Direct horizontal step for t = .048
        move.l  A_VY(a2),d6             ; Select the vertical slope
        addq.l  #4,a0                   ; Move the base from A_X to A_Y
        ai_axis d5,28063,6,22808,3,17968,0,24260,1  ; Use the same coefficients vertically
ai_baiter_moved:
        move.l  A_X(a2),d0              ; Take the new world X
        bsr     ai_wrap                 ; Allow for a seam crossing
        move.l  d0,A_X(a2)              ; Store the wrapped X
        moveq   #SND_LANDERSHOOT,d6     ; Baiters use the lander firing cue
        bra     ai_may_fire             ; Test visibility and firing
ai_swarm_moved:
        move.l  A_Y(a2),d0              ; Read the new swarmer height
        cmpi.l  #4*AI_ONE,d0            ; Is it below the lower margin?
        bge.s   .top                    ; Otherwise check the top
        move.l  #(FIELD_H-4)*AI_ONE,A_Y(a2)  ; Return near the ceiling
        bra.s   .x
.top:
        cmpi.l  #(FIELD_H-4)*AI_ONE,d0  ; Check the upper margin
        ble.s   .x                      ; Keep heights in range
        move.l  #4*AI_ONE,A_Y(a2)       ; Return near the bottom
.x:
        move.l  A_X(a2),d0              ; Read the horizontal position
        cmpi.l  #AI_WORLD,d0            ; Unsigned test catches negative X as well
        blo.s   .fire                   ; Skip the call for the usual case
        bsr     ai_wrap                 ; Correct one seam crossing
        move.l  d0,A_X(a2)              ; Save only when changed
.fire:
        ; Vertical wrap guarantees a visible Y. Reuse the wrapped X
        ; both for the firing test and the sprite projection.
        sub.l   camera,d0               ; Relative X in the current view
        bpl.s   .check
        addi.l  #AI_WORLD,d0            ; Look through the seam
.check:
        cmpi.l  #AI_VIEW,d0             ; Inside the 768-unit view?
        bhs.s   .done                   ; Carry clear means invisible
        subq.w  #1,A_SHOOT(a2)          ; Count only visible ticks
        bmi.s   .shoot                  ; Fire when the timer expires
        moveq   #0,d1                   ; Keep screen X intact in D0
        subq.w  #1,d1                   ; Zero minus one sets carry for the drawing pass
.done:
        rts
.shoot:
        moveq   #SND_SWARMERSHOOT,d0    ; Choose the swarmer cue
        bsr     ai_shoot                ; Create a pending shot
        bra     ai_visible              ; Recover visibility after the call

; Speeds in tenths, rounded to 16.16 once at creation.
ai_tenths:
        dc.l    -98304,-91750,-85197,-78643,-72090,-65536,-58982,-52429  ; -1.5 through -0.8
        dc.l    -45875,-39322,-32768,-26214,-19661,-13107,-6554,0  ; -0.7 through zero
        dc.l    6554,13107,19661,26214,32768,39322,45875,52429  ; +0.1 through +0.8
        dc.l    58982,65536,72090,78643,85197,91750  ; +0.9 through +1.4

; Pick two speeds in tenths. Push the horizontal component one unit farther
; from zero so even a roll of zero drifts to the left.
ai_pod_init:
        moveq   #30,d0                  ; Thirty entries in the table
        jsr     uniform                 ; Choose one
        lsl.w   #2,d0                   ; Four bytes per entry
        lea     ai_tenths(pc),a0        ; Start at -1.5
        move.l  (a0,d0.w),d0            ; Load a signed 16.16 speed
        ble.s   .left                   ; Zero joins the leftward group
        addi.l  #AI_ONE,d0              ; Increase rightward speed by one
        bra.s   .x
.left:
        subi.l  #AI_ONE,d0              ; Make leftward motion a unit faster
.x:
        move.l  d0,A_VX(a2)             ; Save the horizontal component
        moveq   #30,d0                  ; Draw Y independently
        jsr     uniform
        lsl.w   #2,d0                   ; Convert the index to bytes
        lea     ai_tenths(pc),a0        ; Use the entire speed table again
        move.l  (a0,d0.w),A_VY(a2)      ; Vertical speed needs no extra push
        rts

ai_pod:
        bsr     ai_three                ; Cycle the pod artwork
        move.l  A_X(a2),d0              ; Current position
        add.l   A_VX(a2),d0             ; Apply horizontal drift
        bsr     ai_wrap                 ; Wrap in world space
        move.l  d0,A_X(a2)              ; Store the wrapped X
        move.l  A_Y(a2),d0              ; Current height
        add.l   A_VY(a2),d0             ; Apply vertical drift
        bsr.s   ai_wrap_seven           ; Keep the centre inside the seven-unit margins
        bra     ai_visible              ; Report whether the pod is in view

ai_wrap_seven:
        cmpi.l  #7*AI_ONE,d0            ; Below the lower margin?
        bge.s   .top                    ; Otherwise check the ceiling
        move.l  #(FIELD_H-7)*AI_ONE,d0  ; Reappear at the top
        bra.s   .store
.top:
        cmpi.l  #(FIELD_H-7)*AI_ONE,d0  ; Above the upper margin?
        ble.s   .store                  ; Ordinary heights stay unchanged
        move.l  #7*AI_ONE,d0            ; Reappear at the bottom
.store:
        move.l  d0,A_Y(a2)              ; Save the corrected height
        rts

; One formation at a time. The initial retry loop uses zero speed, and
; subsequent groups of three draw a fresh position and velocity.
ai_formation:
        moveq   #7,d0                   ; Seven possible magnitudes
        jsr     uniform
        addq.w  #7,d0                   ; Horizontal speed 7 through 13
        move.w  d0,ai_speed_x           ; Shared by members of this formation
        moveq   #2,d0                   ; Choose a direction
        jsr     uniform
        tst.w   d0                      ; Zero means travel right
        beq.s   .y                      ; Keep the positive sign
        neg.w   ai_speed_x              ; Reverse the whole group
.y:
        moveq   #15,d0                  ; Choose one of fifteen vertical speeds
        jsr     uniform
        lsl.w   #2,d0                   ; Four-byte index
        lea     ai_tenths+32(pc),a0     ; Skip eight entries to start at -0.7
        move.l  (a0,d0.w),ai_speed_y    ; Save a vertical drift from -0.7 to +0.7
        move.w  #WORLD_W,d0             ; X may start anywhere in the world
        jsr     uniform
        swap    d0                      ; Convert to fixed point
        move.l  d0,d4                   ; D4 holds the next starting X
        move.w  #FIELD_H/2,d0           ; Choose from half the playfield height
        jsr     uniform
        swap    d0                      ; Convert to fixed point
        addi.l  #FIELD_H*16384,d0       ; Add one quarter of the field height
        move.l  d0,d5                   ; D5 starts in the middle band
        move.l  #21*32768,d6            ; First spacing is 10.5 units along each axis
        rts

; A group shares a wave height and frequency. Alternate the phase by a quarter
; turn from one bomber to the next. Test the actual displaced position before
; admitting a bomber, so the formation starts outside the view.
ai_bombers:
        moveq   #67,d0                  ; Choose from 67 possible amplitudes
        jsr     uniform
        addi.w  #67,d0                  ; Range 67 through 133
        move.w  d0,ai_amplitude         ; Save the common wave height
        moveq   #15,d0                  ; Choose from fifteen frequencies
        jsr     uniform
        addq.w  #2,d0                   ; Two through sixteen cycles per world
        move.w  d0,ai_waves             ; Save the frequency
        clr.w   ai_cosine               ; First bomber starts with sine
        bsr     ai_formation            ; Pick a starting point and drift
.loop:
        moveq   #DB_BOMBER,d0           ; Select the bomber type
        bsr     ai_alloc                ; Reserve a zeroed slot
        beq.s   .out                    ; Stop if the pool is full
        move.w  ai_amplitude,A_AMPL(a2)  ; Give this member the common amplitude
        move.w  ai_waves,A_WAVES(a2)    ; And the common frequency
        move.w  ai_cosine,A_COS(a2)     ; Save this member's phase
.retry:
        move.l  d4,d0                   ; Try the next horizontal position
        bsr     ai_wrap                 ; Correct any seam crossing
        move.l  d0,A_X(a2)              ; Stage the proposed X
        move.l  d5,A_Y(a2)              ; Stage its height
        add.l   d6,d4                   ; Advance the next candidate diagonally
        add.l   d6,d5
        bsr     ai_formation_move       ; Apply the wave with the initial zero drift
        bsr     ai_visible              ; Would we see the arrival?
        bcc.s   .accept                 ; Accept an off-screen position
        move.w  #WORLD_W,d0             ; Otherwise draw another X
        jsr     uniform
        swap    d0                      ; Put whole units in the top word
        move.l  d0,d4                   ; Replace the candidate X
        bra.s   .retry                  ; Retest this same actor
.accept:
        addi.l  #21*32768,d6            ; Increase the spacing by half a hull width
        eori.w  #1,ai_cosine            ; Swap sine and cosine for the next member
        move.w  ai_speed_x,A_VX(a2)     ; Install the real horizontal drift
        move.l  ai_speed_y,A_VY(a2)     ; Keep the fractional vertical speed
        bsr     ai_append               ; Add the accepted member
        bsr     ai_enter                ; Start its arrival effect
        subq.w  #1,d7                   ; Count the bombers still to place
        moveq   #0,d0                   ; Prepare a long dividend
        move.w  d7,d0                   ; Copy the remaining count
        divu    #3,d0                   ; Divide into groups of three
        swap    d0                      ; Bring the remainder down
        tst.w   d0                      ; At a group boundary?
        bne.s   .another                ; Stay with this formation if not
        bsr     ai_formation            ; Draw another start even at the final boundary
.another:
        tst.w   d7                      ; Any bombers left?
        bne     .loop                   ; Create another slot
.out:
        rts

; Movement comes first. A mine stays at the point where the bomber dropped it.
; Saving A2 matters because ai_alloc returns the new actor in the same
; register as the parent.
ai_bomber:
        bsr.s   ai_formation_move       ; Follow the formation wave
        moveq   #100,d0                 ; Test one of a hundred values
        jsr     uniform                 ; Roll even for a distant bomber
        cmpi.w  #96,d0                  ; Only 97, 98 and 99 drop mines
        bls.s   .pose                   ; Otherwise update the pose
        move.l  a2,-(sp)                ; Save the bomber
        move.l  A_X(a2),d4              ; Remember its new X
        move.l  A_Y(a2),d5              ; And its new height
        moveq   #DB_BOMB,d0             ; Request a stationary mine
        bsr     ai_alloc                ; A2 now names the mine
        beq.s   .resume                 ; Recover the bomber even on failure
        move.l  d4,A_X(a2)              ; Leave the mine at this X
        move.l  d5,A_Y(a2)              ; And at this height
        bsr     ai_defer                ; Add only after the actor pass
.resume:
        movea.l (sp)+,a2                ; Restore the bomber pointer
.pose:
        subq.w  #1,A_ANIM(a2)           ; Count down the roll animation
        bpl     ai_visible              ; Hold the current pose
        move.w  #1,A_ANIM(a2)           ; Change every second tick
        addq.w  #1,A_FRAME(a2)          ; Next roll step
        andi.w  #15,A_FRAME(a2)         ; Wrap after sixteen pivots
        move.w  A_COLOUR(a2),d0         ; Choose a colour bank
        addi.w  #16,d0                  ; Each bank contains sixteen poses
        cmpi.w  #48,d0                  ; Three banks in all
        blo.s   .set                    ; Keep a valid bank
        moveq   #0,d0                   ; Return to the first
.set:
        move.w  d0,A_COLOUR(a2)         ; Store the bank separately
        add.w   A_FRAME(a2),d0          ; Combine bank and roll step
        move.w  d0,A_POSE(a2)           ; Final frame index for the renderer
        bra     ai_visible              ; Return the updated visibility

; In half-units the period is 12288. Fold each 3072-step quadrant onto
; a 257-point unsigned 1.15 sine table, linearly interpolating the 12
; substeps. The height is the change in offset plus linear drift.
; Two bits of the quadrant number recover the complete curve from a quarter
; wave. Bit zero reverses alternate quarters. Bit one changes the sign in the
; second half of the cycle.
ai_formation_move:
        move.l  A_X(a2),d0              ; Read this member's X
        add.l   A_VX(a2),d0             ; Add formation speed
        bsr     ai_wrap                 ; Wrap at one world
        move.l  d0,A_X(a2)              ; Store before looking up height
        add.l   d0,d0                   ; Double X so a half unit becomes an integer
        swap    d0                      ; Bring down the half-unit count
        mulu    A_WAVES(a2),d0          ; Repeat the wave across the world
        tst.w   A_COS(a2)               ; Does this bomber use cosine?
        beq.s   .phase                  ; Sine needs no phase adjustment
        addi.l  #3072,d0                ; Cosine leads sine by one quarter turn
.phase:
        divu    #3072,d0                ; Quotient is quadrant, remainder is phase within it
        move.w  d0,d3                   ; Save the quadrant number
        clr.w   d0                      ; Drop the quotient from D0
        swap    d0                      ; Keep only the local phase
        btst    #0,d3                   ; Is this an odd quadrant?
        beq.s   .sample                 ; Even quarters run forwards
        neg.w   d0                      ; Reflect the phase
        addi.w  #3072,d0                ; Count back from 3072
.sample:
        divu    #12,d0                  ; Twelve phase steps per sample interval
        move.w  d0,d1                   ; Save the lower sample index
        add.w   d1,d1                   ; Two bytes per sine value
        lea     ai_sine(pc),a0          ; Quarter-wave lookup
        move.w  (a0,d1.w),d2            ; Read the lower endpoint
        swap    d0                      ; Expose the interpolation remainder
        tst.w   d0                      ; Exactly on a sample?
        beq.s   .scale                  ; Avoid reading past the final endpoint
        move.w  2(a0,d1.w),d1           ; Read the upper value
        sub.w   d2,d1                   ; Difference across this interval
        mulu    d1,d0                   ; Weight by the substep
        addq.l  #6,d0                   ; Half of twelve for rounding
        divu    #12,d0                  ; Divide by the interval length
        add.w   d0,d2                   ; Add the interpolated rise
.scale:
        mulu    A_AMPL(a2),d2           ; Scale by the bomber's amplitude
        add.l   d2,d2                   ; Convert 15 fractional bits to 16
        btst    #1,d3                   ; In the lower half of the cycle?
        beq.s   .position               ; Keep the positive displacement
        neg.l   d2                      ; Reflect the wave below the centre
.position:
        move.l  A_Y(a2),d0              ; Start from the previous height
        add.l   A_VY(a2),d0             ; Apply linear drift
        sub.l   A_OFFSET(a2),d0         ; Remove the last wave offset to avoid accumulation
        add.l   d2,d0                   ; Apply the new offset exactly once
        move.l  d2,A_OFFSET(a2)         ; Remember it for the next tick
        bra     ai_wrap_seven           ; Use the pod's vertical wrap rule

; round(sin(i*pi/512)*32768), i=0..256
ai_sine:
        dc.w    0,201,402,603,804,1005,1206,1407,1608,1809,2009,2210  ; First quarter begins at zero
        dc.w    2411,2611,2811,3012,3212,3412,3612,3812,4011,4211,4410,4609
        dc.w    4808,5007,5205,5404,5602,5800,5998,6195,6393,6590,6787,6983
        dc.w    7180,7376,7571,7767,7962,8157,8351,8546,8740,8933,9127,9319
        dc.w    9512,9704,9896,10088,10279,10469,10660,10850,11039,11228,11417,11605
        dc.w    11793,11980,12167,12354,12540,12725,12910,13095,13279,13463,13646,13828
        dc.w    14010,14192,14373,14553,14733,14912,15091,15269,15447,15624,15800,15976
        dc.w    16151,16326,16500,16673,16846,17018,17190,17361,17531,17700,17869,18037
        dc.w    18205,18372,18538,18703,18868,19032,19195,19358,19520,19681,19841,20001
        dc.w    20160,20318,20475,20632,20788,20943,21097,21251,21403,21555,21706,21856
        dc.w    22006,22154,22302,22449,22595,22740,22884,23028,23170,23312,23453,23593
        dc.w    23732,23870,24008,24144,24279,24414,24548,24680,24812,24943,25073,25202
        dc.w    25330,25457,25583,25708,25833,25956,26078,26199,26320,26439,26557,26674
        dc.w    26791,26906,27020,27133,27246,27357,27467,27576,27684,27791,27897,28002
        dc.w    28106,28209,28311,28411,28511,28610,28707,28803,28899,28993,29086,29178
        dc.w    29269,29359,29448,29535,29622,29707,29792,29875,29957,30038,30118,30196
        dc.w    30274,30350,30425,30499,30572,30644,30715,30784,30853,30920,30986,31050
        dc.w    31114,31177,31238,31298,31357,31415,31471,31527,31581,31634,31686,31737
        dc.w    31786,31834,31881,31927,31972,32015,32058,32099,32138,32177,32214,32251
        dc.w    32286,32319,32352,32383,32413,32442,32470,32496,32522,32546,32568,32590
        dc.w    32610,32629,32647,32664,32679,32693,32706,32718,32729,32738,32746,32753
        dc.w    32758,32762,32766,32767,32768  ; The final value represents exactly one in unsigned 1.15

; Mines have no drift. They expire when their lifetime runs out or the camera
; leaves them behind. The normal actor pass will reclaim the marked slot.
ai_bomb:
        tst.w   A_TIMER(a2)             ; Time left?
        beq.s   .dead                   ; Expire after the final countdown
        bsr     ai_visible              ; Still inside the camera view?
        bcc.s   .dead                   ; Discard an off-screen mine
        subq.w  #1,A_TIMER(a2)          ; Spend one visible tick
        subq.w  #1,A_ANIM(a2)           ; Count down the blink
        bpl.s   .keep                   ; Keep the current image
        move.w  #7,A_ANIM(a2)           ; Hold the next image for eight ticks
        eori.w  #1,A_POSE(a2)           ; Alternate between two poses
.keep:
        ori     #1,ccr                  ; Return carry set with the projected X still in D0
        rts
.dead:
        move.w  #1,A_DEAD(a2)           ; Request removal
        bra     ai_visible              ; Report visibility for this last pass

; Move by fractional velocities, but accumulate the whole distance computed at
; launch. Range and height decide when the bullet expires. Horizontal
; scrolling alone never consumes it.
ai_bullet:
        move.l  A_X(a2),d0              ; Start at the current X
        add.l   A_VX(a2),d0             ; Add horizontal travel
        bsr     ai_wrap                 ; Wrap through the seam
        move.l  d0,A_X(a2)              ; Save the new X
        move.l  A_VY(a2),d0             ; Take the vertical component
        add.l   d0,A_Y(a2)              ; Add it directly to the height
        move.w  A_STEP(a2),d0           ; Whole distance per tick
        add.w   d0,A_DISTANCE(a2)       ; Accumulate travel independently of wrapping
        cmpi.w  #640,A_DISTANCE(a2)     ; Is the bullet past its range?
        bhi.s   .dead                   ; Exactly 640 is still allowed
        move.l  A_Y(a2),d0              ; Read height
        beq.s   .dead                   ; Zero hits the lower boundary
        cmpi.l  #FIELD_H*AI_ONE,d0      ; Compare with the field ceiling
        blo     ai_visible              ; Unsigned test also rejects negative heights
.dead:
        move.w  #1,A_DEAD(a2)           ; Mark the expired slot
        bra     ai_visible              ; Return through the common projection

; Divide a signed Q16.16 displacement by the bullet travel time, 37.5.
; Split into two unsigned divisions so long displacements cannot overflow.
ai_aim:
        move.l  d0,d2                   ; Remember the original sign
        bpl.s   .divide                 ; Positive magnitude is ready
        neg.l   d0                      ; Work on the absolute displacement
.divide:
        add.l   d0,d0                   ; Divide by 37.5 by doubling and dividing by 75
        addi.l  #37,d0                  ; Round the positive quotient to nearest
        move.l  d0,d1                   ; Make a copy for the high division
        clr.w   d1                      ; Separate the high half
        swap    d1                      ; Move it into the low word
        divu    #75,d1                  ; First quotient and remainder
        move.w  d1,d3                   ; Keep the high quotient
        move.w  d0,d1                   ; Attach the original low word to the remainder
        divu    #75,d1                  ; Complete the division
        move.w  d3,d0                   ; Recover the high quotient
        swap    d0                      ; Move it to its proper half
        move.w  d1,d0                   ; Insert the low quotient
        tst.l   d2                      ; Was the displacement negative?
        bpl.s   .out                    ; Keep the positive result
        neg.l   d0                      ; Restore the original direction
.out:
        rts

; Split the magnitude into an integer H and fraction L/65536. Squaring gives H
; squared, twice the cross product H*L/65536 and L squared divided by 2^32.
; Each multiply now fits the 68000's word operands.
; One squared velocity component. Keep the integer in d0 and all
; 32 fractional bits in d1 so two individually sub-unit terms can
; still produce an integer carry. d3 is zero throughout.
ai_square:
        tst.l   d0                      ; Only the magnitude matters
        bpl.s   .abs
        neg.l   d0                      ; Make a negative component positive
.abs:
        move.w  d0,d1                   ; Save L
        move.w  d0,d2                   ; Another copy for the low square
        mulu    d0,d2                   ; D2 holds L squared
        swap    d0                      ; Bring down H
        mulu    d0,d1                   ; D1 holds H times L
        mulu    d0,d0                   ; D0 holds H squared
        add.l   d1,d1                   ; Double the cross product
        swap    d1                      ; Separate its whole and fractional parts
        add.w   d1,d0                   ; Add the whole part to the integer total
        clr.w   d1                      ; Keep its fraction in the top half of D1
        add.l   d2,d1                   ; Add the full low square
        addx.w  d3,d0                   ; ADDX folds a fractional carry into the integer
        rts

; WCBullet adds floor(|velocity|) on every tick. An aimed shot has
; |vx| <= 3072/37.5+30 and |vy| <= 480/37.5. Seven bits suffice.
ai_step:
        moveq   #0,d3                   ; Zero for the carry step in ai_square
        move.l  A_VX(a2),d0             ; Start with horizontal speed
        bsr.s   ai_square               ; Square it including all fractional bits
        move.w  d0,-(sp)                ; Save the integer word
        move.l  d1,-(sp)                ; Save all 32 fractional bits
        move.l  A_VY(a2),d0             ; Now take vertical speed
        bsr.s   ai_square               ; Form the second square
        add.l   (sp)+,d1                ; Add the fractions first, setting X on overflow
        move.w  (sp)+,d2                ; MOVE preserves X while recovering the integer
        addx.w  d2,d0                   ; Add both integers and the fractional carry
        lea     ai_squares(pc),a0       ; Table of candidate squares
        moveq   #0,d1                   ; Best root so far, stored as a byte offset
        move.w  #128,d2                 ; First trial is index 64 times two

; Build the integer square root from the top bit down. Try adding each bit and
; keep it only if its square still fits. Offsets are even because each table
; entry is one word.
.loop:
        move.w  d1,d3                   ; Start with accepted bits
        or.w    d2,d3                   ; Turn on this trial bit
        cmp.w   (a0,d3.w),d0            ; Would the new square exceed the sum?
        blo.s   .lower                  ; Too large, leave the bit clear
        move.w  d3,d1                   ; Keep the larger candidate
.lower:
        lsr.w   #1,d2                   ; Move to the next lower bit
        cmpi.w  #1,d2                   ; The last usable byte offset bit is 2
        bhi.s   .loop                   ; Try the remaining bits
        lsr.w   #1,d1                   ; Convert byte offset to the actual root
        move.w  d1,A_STEP(a2)           ; Reuse the resulting distance every tick
        rts

ai_squares:
AI_SQ   set 0                           ; First candidate is zero
        rept 128                        ; Generate squares for 0 through 127
        dc.w AI_SQ*AI_SQ                ; Squared speed threshold
AI_SQ   set AI_SQ+1                     ; Next possible root
        endr

; d0 cue. Firing can only append to the pending queue. The projectile
; becomes collision-active during this tick's commit, before moving.
ai_shoot:
        jsr     sound_play              ; Use the caller's firing cue
        move.l  a2,-(sp)                ; Preserve the shooter while allocating
        moveq   #DB_BULLET,d0           ; Request an enemy bullet
        bsr     ai_alloc                ; A2 receives the new slot
        beq.s   .reset                  ; A failed shot still resets the firing timer
        movea.l (sp),a0                 ; Look up the parent without popping it
        move.l  A_X(a0),A_X(a2)         ; Start at its stored X
        move.l  A_Y(a0),A_Y(a2)         ; And its stored Y
        bsr     ai_dx                   ; Shortest displacement to the ship
        bsr     ai_aim                  ; Turn that displacement into horizontal speed
        add.l   velocity,d0             ; Lead the ship by its current velocity
        move.l  d0,A_VX(a2)             ; Save the aimed X component
        move.l  player_y,d0             ; Target height
        sub.l   A_Y(a2),d0              ; Subtract firing height
        bsr     ai_aim                  ; Use the same travel time vertically
        move.l  d0,A_VY(a2)             ; Save the vertical component
        bsr     ai_step                 ; Compute the range increment once
        bsr     ai_defer                ; Publish the shot at the end of the actor pass
.reset:
        movea.l (sp)+,a2                ; Recover the shooter
        cmpi.w  #DB_LANDER,A_ID(a2)     ; Which firing delay applies?
        beq.s   .lander                 ; Landers have a longer delay
        cmpi.w  #DB_SWARMER,A_ID(a2)    ; Check for the swarmer's minimum
        beq.s   .swarm
        moveq   #45,d0                  ; Other pursuers use 45 choices
        jsr     uniform                 ; Zero through 44
        bra.s   .store
.lander:
        moveq   #120,d0                 ; Lander has 120 possible values
        jsr     uniform
        addq.w  #7,d0                   ; Seven through 126
        bra.s   .store
.swarm:
        moveq   #120,d0                 ; Same number of choices for swarmers
        jsr     uniform
        addi.w  #22,d0                  ; Twenty-two through 141
.store:
        move.w  d0,A_SHOOT(a2)          ; Reload the original shooter's firing delay
        rts

; Model a failed hyperspace roll using ordinary collision handling. A newly
; cleared bullet has zero velocity. Put it at the ship and let the next actor
; commit make it a contact.
hyper_bullet:
        move.l  a2,-(sp)                ; Preserve the caller's actor
        moveq   #DB_BULLET,d0           ; Same type as a fired shot
        bsr     ai_alloc                ; Allocate with motion fields cleared
        beq.s   .done                   ; No slot to place
        move.l  world_x,A_X(a2)         ; Exact ship X
        move.l  player_y,A_Y(a2)        ; Exact ship height
        bsr     ai_defer                ; Enter by the usual pending list
.done:
        movea.l (sp)+,a2                ; Restore the saved pointer
        rts

        section vars,bss
ai_cosine:      ds.w    1               ; Phase for the next bomber
ai_speed_x:     ds.w    1               ; Whole horizontal formation speed
ai_speed_y:     ds.l    1               ; Fractional vertical drift
ai_amplitude:   ds.w    1               ; Shared wave height
ai_waves:       ds.w    1               ; Cycles per trip around the world
        section code,code
