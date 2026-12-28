; A lander and its chosen human point at one another through A_LINK. The
; player's passengers instead appear in ai_cargo. Freeing a person has to
; account for both places where another actor might still be holding an
; address.
; The walking, capture, falling and rescue states share the same slot.
; a0 human. Release its host and remove this passenger from the ship.
ai_release:
        movea.l A_LINK(a0),a1           ; Follow the human's link to a lander
        move.l  a1,d0                   ; Is the pointer null?
        beq.s   .state                  ; No partner to detach
        clr.l   A_LINK(a1)              ; Clear the lander's return link
        clr.w   A_STATE(a1)             ; Let that lander choose a fresh course
        clr.l   A_LINK(a0)              ; Clear the human's link too
.state:
        cmpi.w  #H_HOIST,A_STATE(a0)    ; Was the person already climbing?
        beq.s   .fall                   ; A release in mid-air starts a fall
        clr.w   A_STATE(a0)             ; Otherwise allow a fresh walking target
        bra.s   .cargo                  ; Check the passenger list as well
.fall:
        move.w  #H_FALL,A_STATE(a0)     ; Gravity takes over on the next human update
.cargo:
        move.w  ai_carried,d0           ; Count the ship's passengers
        subq.w  #1,d0                   ; Prepare a bounded search
        bmi.s   .out                    ; Nothing aboard
        lea     ai_cargo,a1             ; Start with the first pointer
.find:
        cmpa.l  (a1)+,a0                ; Compare this passenger's address and advance
        dbeq    d0,.find                ; Stop on equality or after the last candidate
        bne.s   .out                    ; Not one of the player's passengers
        subq.w  #1,ai_carried           ; Shorten the passenger list
        subq.w  #1,d0                   ; D0 counted entries after the match
        bmi.s   .out                    ; No gap to fill at the end
        lea     -4(a1),a0               ; Write one pointer behind the reader
.copy:
        move.l  (a1)+,(a0)+             ; Close the hole with the next passenger
        dbra    d0,.copy                ; Preserve their relative order
.out:
        rts

; A2 points at a falling person whose rectangle met the hull. Keep the same
; slot in the world list and add its address to the ship's passenger list.
ai_catch:
        move.w  ai_carried,d0           ; Index of the next free passenger position
        cmpi.w  #AI_PASSENGERS,d0       ; Is there room aboard?
        bhs     ai_full                 ; Guard the end of the array
        addq.w  #1,ai_carried           ; Count the new arrival
        add.w   d0,d0                   ; Double twice to address a long pointer
        add.w   d0,d0
        lea     ai_cargo,a0             ; Base of the passenger list
        move.l  a2,(a0,d0.w)            ; Append this person's stable address
        move.w  #H_CAUGHT,A_STATE(a2)   ; Stop walking or falling independently
        clr.w   A_HEIGHT(a2)            ; Forget the length of the fall
        rts

; The ship was hit. Mark everyone aboard for the normal death pass before
; emptying the passenger list.
ai_lose_cargo:
        move.w  ai_carried,d0           ; People still on board
        subq.w  #1,d0                   ; One pass per passenger
        bmi.s   .done                   ; No passengers to lose
        lea     ai_cargo,a0             ; First address
.loop:
        movea.l (a0)+,a1                ; Follow the next pointer
        move.w  #1,A_DEAD(a1)           ; Death will be processed with the other actors
        dbra    d0,.loop                ; Mark the whole group
        clr.w   ai_carried              ; No one is attached to the ship now
.done:
        rts

; The drawing table samples the ridge every eight pixels. At 12/5 logical
; units per pixel that is 96/5 units between samples. Scale X by five so we
; can find the two neighbours with an integer divide by 96.
; d0 world X -> interpolated height, both 16.16. Walkers need fractional
; limits. Rounding the slopes changes how long a captured human takes to
; reach the ceiling, which also changes the subsequent random sequence.
; Let 5*x = 96*i + t. Height = ((200-row[i])*96 + t*(row[i]-row[i+1]))/40.
ai_ground:
        cmpi.l  #AI_WORLD,d0            ; A walker can target the exact end of the world
        bne.s   .scale                  ; Other positions are already suitable
        moveq   #0,d0                   ; Use the first sample again at the seam
.scale:
        move.l  d0,d1                   ; Keep X for the last addition
        lsl.l   #2,d1                   ; Four times X
        add.l   d0,d1                   ; Now five times X
        move.w  d1,d0                   ; Save its fractional word separately
        clr.w   d1                      ; Keep only the whole part
        swap    d1                      ; Bring the integer down for division
        divu    #96,d1                  ; Low word is sample index i, high word remainder t
        lea     ground_rows,a0          ; One byte per skyline sample
        adda.w  d1,a0                   ; Address the first neighbour
        moveq   #0,d2                   ; Zero-extend its row number
        move.b  (a0)+,d2                ; Read row i and advance to i+1
        move.w  #200,d3                 ; Convert screen row to height from below
        sub.w   d2,d3                   ; Height of the first neighbour
        mulu    #96,d3                  ; Scale for interpolation
        sub.b   (a0),d2                 ; Signed change in height across the interval
        ext.w   d2                      ; Extend the byte slope to a signed word
        swap    d1                      ; Bring down the remainder t
        muls    d2,d1                   ; Scale the slope by whole steps into the interval
        add.w   d1,d3                   ; Add that change to the first height
        tst.w   d0                      ; Was there a fractional step too?
        bne.s   .fraction               ; Use the full calculation for a fractional position
        divu    #40,d3                  ; Otherwise divide the integer numerator by 40
        swap    d3                      ; Put the quotient above its remainder
        move.w  d3,d1                   ; Remainder selects a fraction from 0/40 to 39/40
        add.w   d1,d1                   ; Two bytes per fraction
        move.w  .fortieths(pc,d1.w),d3  ; Replace the remainder with its rounded 16-bit fraction
        move.l  d3,d0                   ; Return the combined height
        rts

; The remaining step is unsigned but the slope can be negative. Multiply
; magnitudes with MULU so a fraction above one half never looks negative.
; Apply the sign by choosing ADD or SUB.
.fraction:
        swap    d3                      ; Shift the integer numerator above the fraction
        tst.w   d2                      ; Which way does the segment slope?
        bpl.s   .positive               ; Add a positive correction
        neg.w   d2                      ; Take the slope magnitude
        mulu    d2,d0                   ; Multiply by the unsigned fractional part
        sub.l   d0,d3                   ; Subtract for a downward slope
        bra.s   .divide
.positive:
        mulu    d2,d0                   ; Scale an upward slope
        add.l   d0,d3                   ; Add its fractional contribution
.divide:
        addi.l  #20,d3                  ; Half of 40 rounds the last quotient bit
        move.l  d3,d1                   ; Prepare long division in two halves
        clr.w   d1                      ; Separate the whole part
        swap    d1                      ; Bring it into the dividend
        divu    #40,d1                  ; Divide the upper half first
        move.w  d1,d0                   ; Keep the whole quotient
        swap    d0                      ; Make it the integer part of the result
        move.w  d3,d1                   ; Bring the fraction down after the remainder
        divu    #40,d1                  ; Second division gives the low 16 bits
        move.w  d1,d0                   ; Complete D0.L
        rts
.fortieths:
        dc.w    0,1638,3277,4915,6554,8192,9830,11469  ; Rounded multiples of 65536/40, starting at zero
        dc.w    13107,14746,16384,18022,19661,21299,22938,24576
        dc.w    26214,27853,29491,31130,32768,34406,36045,37683
        dc.w    39322,40960,42598,44237,45875,47514,49152,50790
        dc.w    52429,54067,55706,57344,58982,60621,62259,63898  ; Last row ends at 39/40

; WCPlayer tests last tick's first passenger before updating the whole stack.
; Every passenger rides at the same point beneath the ship. One ground test
; therefore decides whether we can deliver the entire group.
ais_cargo:
        tst.w   ai_carried              ; Anyone aboard?
        bne.s   .check                  ; Only look up terrain if we have passengers
        rts
.check:
        movem.l d6-d7/a2-a3,-(sp)
        lea     ai_cargo,a3             ; Start of the passenger list
        movea.l (a3),a2                 ; Use the first slot for the landing test
        move.l  A_X(a2),d0              ; Its previous world position
        bsr     ai_ground               ; Interpolate the ridge at that X
        move.w  ai_carried,d7           ; Count the whole stack
        subq.w  #1,d7                   ; Loop over all passengers
        cmp.l   A_Y(a2),d0              ; Is the ground above the rider?
        bgt.s   .deliver                ; A strict crossing completes delivery
        move.l  world_x,d0              ; Otherwise follow the new ship X
        move.l  player_y,d1             ; Take the ship's height
        subi.l  #27*AI_ONE,d1           ; Hang the group 27 units below it
.move:
        movea.l (a3)+,a0                ; Next passenger
        move.l  d0,A_X(a0)              ; Keep directly below the pilot
        move.l  d1,A_Y(a0)              ; Give every passenger the same height
        dbra    d7,.move                ; Move the whole group together
        bra.s   .out
.deliver:
        movea.l (a3)+,a0                ; Read a delivered person's slot
        clr.w   A_STATE(a0)             ; Allow that person to choose a walk again
        move.w  #500,d0                 ; Delivery earns 500 per person
        jsr     game_score              ; Credit the active player
        dbra    d7,.deliver             ; Award each member independently
        clr.w   ai_carried              ; Detach the whole stack
        moveq   #SND_WESSELS,d0         ; Choose the landing cue
        jsr     sound_play              ; One sound for the group
        move.l  A_X(a2),d2              ; Use the first person's X for the label
        sub.l   camera,d2               ; Convert to screen space
        swap    d2                      ; Keep whole units
        subi.w  #48,d2                  ; Start the label to the left
        move.w  A_Y(a2),d3              ; Use the passenger's height
        move.w  #500,d0                 ; Show the individual award
        jsr     fx_score                ; Queue one floating label
.out:
        movem.l (sp)+,d6-d7/a2-a3
        rts

; State zero chooses a walking destination. A lander or the player supplies
; the position of a captured person. Only a walker or someone falling needs to
; update a position here.
ai_human:
        move.w  A_STATE(a2),d0          ; Read this person's state
        beq.s   .init                   ; Choose a new destination
        cmpi.w  #H_WALK,d0              ; Walking independently?
        beq.s   .walk                   ; Run the walking step
        cmpi.w  #H_FALL,d0              ; Falling after release?
        beq     .fall                   ; Test the landing
        bra     ai_visible              ; Otherwise just report visibility
.init:
        move.l  #48*AI_ONE,d0           ; Aim 48 units ahead
        tst.w   A_DIR(a2)               ; Check the facing
        bpl.s   .target                 ; Keep a rightward offset
        neg.l   d0                      ; Use a leftward offset
.target:
        add.l   A_X(a2),d0              ; Add it to the current X
        cmpi.l  #AI_WORLD,d0            ; Exactly at the far seam?
        beq.s   .ridge                  ; Preserve that endpoint for the walking comparison
        bsr     ai_wrap                 ; Wrap other crossings
.ridge:
        move.l  d0,A_TX(a2)             ; Remember the target X
        bsr     ai_ground               ; Find the ground at the destination
        move.l  d0,d4                   ; Keep its full fractional height
        swap    d0                      ; Expose the integer height for a roll
        subi.w  #16,d0                  ; Leave room for the margins
        jsr     uniform                 ; Choose how far below the ridge to walk
        addq.w  #8,d0                   ; Keep at least eight units below it
        move.l  d4,A_TY(a2)             ; Start from the exact terrain height
        sub.w   d0,A_TY(a2)             ; Subtract only whole units
        move.w  #H_WALK,A_STATE(a2)     ; Next update can walk
        bra     ai_visible              ; Return screen X and visibility
.walk:
        tst.w   ai_mod10                ; Walk every tenth frame
        bne     ai_visible              ; Other frames hold position
        move.l  A_Y(a2),d0              ; Current height
        cmp.l   A_TY(a2),d0             ; Compare with the destination
        beq.s   .horizontal             ; Already level
        bgt.s   .down                   ; Too high, step down
        addq.w  #1,A_Y(a2)              ; Raise the integer word by one
        bra.s   .horizontal
.down:
        subq.w  #1,A_Y(a2)              ; Drop one unit
.horizontal:
        move.l  #3*AI_ONE,d1            ; Horizontal stride is three units
        tst.w   A_DIR(a2)               ; Choose the sign
        bpl.s   .step                   ; Rightward step
        neg.l   d1                      ; Leftward step
.step:
        move.l  A_X(a2),d0              ; Current world X
        cmp.l   A_TX(a2),d0             ; Already at the target?
        beq.s   .turn                   ; Step past it and choose again
        add.l   d1,d0                   ; Otherwise take the regular stride
        move.l  d0,d2                   ; Measure from the new X
        sub.l   A_TX(a2),d2             ; Signed distance from the goal
        addi.l  #AI_ONE-1,d2            ; Bias the open interval between -1 and +1
        cmpi.l  #2*AI_ONE-2,d2          ; Largest biased distance still inside
        bhi.s   .ground                 ; Farther away, keep this goal
.turn:
        add.l   d1,d0                   ; Take the final stride beyond the goal
        clr.w   A_STATE(a2)             ; Pick a new destination on the next visit
.ground:
        bsr     ai_wrap                 ; Wrap before sampling the terrain
        move.l  d0,A_X(a2)              ; Save the new X
        bsr     ai_ground               ; Compute the local ridge
        cmp.l   A_Y(a2),d0              ; Is the walker above it?
        bge.s   .anim                   ; Below the ridge is allowed
        move.l  d0,A_Y(a2)              ; Bring a high walker down to the surface
.anim:
        eori.w  #1,A_POSE(a2)           ; Swap walking poses
        bra     ai_visible              ; Test the new position
.fall:
        move.l  A_X(a2),d0              ; Fall at fixed world X
        bsr     ai_ground               ; Find the current ground height
        cmp.l   A_Y(a2),d0              ; Did the person reach the ridge?
        bge.s   .land                   ; Check the duration before awarding points
        subq.w  #2,A_Y(a2)              ; Otherwise drop two units
        addq.w  #1,A_HEIGHT(a2)         ; Count how many ticks this fall has lasted
        bra     ai_visible              ; Return while still catchable
.land:
        cmpi.w  #50,A_HEIGHT(a2)        ; Fifty falling steps reach the fatal threshold
        bhs.s   .crash                  ; A long fall cannot be survived
        moveq   #SND_WESSELS,d0         ; Choose the safe landing cue
        jsr     sound_play              ; Play on touching the ground
        move.w  A_LASTX(a2),d2          ; Use the last visible X
        subi.w  #48,d2                  ; Place the text to the left
        move.w  A_LASTY(a2),d3          ; Use the matching saved Y
        move.w  #250,d0                 ; Show 250 for a safe unassisted landing
        jsr     fx_score                ; Queue the floating text
        move.w  #250,d0                 ; Reload points after the effect call
        jsr     game_score              ; Credit this pilot
        bra.s   .reset                  ; Return to walking
.crash:
        bsr     ai_explode              ; Mark the fatal impact for removal
.reset:
        clr.w   A_HEIGHT(a2)            ; Reset the fall counter
        move.w  #H_WALK,A_STATE(a2)     ; Restore the walking state
        bra     ai_visible              ; Report visibility for this pass

; Patrol tests the old lander X. Its beam and the walker have a combined
; half width of 15 units. No seam wrap for the abduction beam.
ai_seek:
        tst.w   A_WAIT(a2)              ; Is this lander between searches?
        beq.s   .scan                   ; Ready to look for a walker
        subq.w  #1,A_WAIT(a2)           ; Wait one more tick
        rts
.scan:
        move.w  ai_human_end,d6         ; Only scan the human prefix of the list
        subq.w  #1,d6                   ; Prepare the bounded search
        bmi.s   .out                    ; No candidates
        move.l  a3,-(sp)                ; Keep the outer actor iterator safe
        lea     ai_order,a3             ; Search from the first person
.loop:
        movea.l (a3)+,a0                ; Follow the next candidate
        move.w  A_X(a0),d0              ; Use whole X for the first rejection
        sub.w   A_X(a2),d0              ; Horizontal distance from the lander
        addi.w  #15,d0                  ; Shift the interval by fifteen
        cmpi.w  #30,d0                  ; Width of the possible overlap
        bhi.s   .next                   ; Skip clearly distant people
        cmpi.w  #H_WALK,A_STATE(a0)     ; Is this person walking freely?
        bne.s   .next                   ; Already claimed or falling
        cmpi.w  #DB_HUMAN,A_ID(a0)      ; Verify the slot type as well
        bne.s   .next
        move.l  A_X(a0),d0              ; Now use full precision
        sub.l   A_X(a2),d0              ; Exact separation of the centres
        addi.l  #15*AI_ONE,d0           ; Measure from the left limit
        beq.s   .next                   ; Touching that limit is a miss
        cmpi.l  #30*AI_ONE,d0           ; Check the right limit
        bhs.s   .next                   ; Require strict overlap here too
        move.l  A_Y(a0),d0              ; Check vertical reach
        addi.l  #12*AI_ONE,d0           ; Include the human's twelve-unit half height
        beq.s   .next                   ; Top edge only touches zero
        cmpi.l  #(FIELD_H+24)*AI_ONE,d0  ; Other limit includes the full human height
        bhs.s   .next                   ; Reject beyond either end using unsigned comparison
        moveq   #100,d0                 ; Roll for a capture
        jsr     uniform                 ; Draw from 0 through 99
        cmpi.w  #60,d0                  ; First sixty values succeed
        blo.s   .take                   ; Claim the selected walker
        move.w  #18,A_WAIT(a2)          ; Delay the next search after a failed roll
.next:
        dbra    d6,.loop                ; Finish checking the current list
        movea.l (sp)+,a3                ; Restore the outer iterator
.out:
        rts
.take:
        movea.l -4(a3),a0               ; Recover the pointer passed by postincrement
        move.l  a2,A_LINK(a0)           ; Human remembers the lander
        move.l  a0,A_LINK(a2)           ; Lander remembers the human
        clr.w   A_HEIGHT(a0)            ; Clear any previous fall length
        move.w  #H_CAUGHT,A_STATE(a0)   ; Reserve the walker during descent
        move.w  #LA_SELECTED,A_STATE(a2)  ; Switch the lander to its approach
        movea.l (sp)+,a3                ; Restore the original list position
        rts

; D4 and D5 hold the proposed next centre. Keep the slot unchanged during the
; approach so the patrol beam checks the previous X. The firing path checks
; the proposed X against the view before storing it.
; Retain the old position until visibility and firing have been checked.
ai_lander:
        move.l  A_X(a2),d4              ; Start from current X
        move.l  A_Y(a2),d5              ; Start from current height
        move.w  A_STATE(a2),d0          ; Which stage of abduction?
        beq.s   .init                   ; Zero needs a new course
        cmpi.w  #LA_SEEK,d0             ; Flying to patrol height?
        beq.s   .seek
        cmpi.w  #LA_PATROL,d0           ; Looking for a walker?
        beq     .patrol
        movea.l A_LINK(a2),a0           ; The other states need a linked person
        move.l  a0,d1                   ; Check the pointer
        beq.s   .init                   ; A lost target requires a fresh course
        cmpi.w  #LA_SELECTED,d0         ; Still moving in for pickup?
        beq     .selected               ; Approach the stationary walker
        bra     .captured               ; Otherwise climb together
.init:
        moveq   #3,d0                   ; Three initial horizontal choices
        jsr     uniform                 ; Roll 0, 1 or 2
        subq.w  #1,d0                   ; Centre on zero
        move.w  d0,d1                   ; Remember the signed choice
        add.w   d1,d0                   ; Double it
        add.w   d1,d0                   ; Triple it
        move.w  d0,A_VX(a2)             ; Whole velocity is -3, 0 or 3
        move.w  #WORLD_W,d0             ; Pick a destination across the world
        jsr     uniform
        move.w  d0,A_TX(a2)             ; Store whole target X
        move.w  #FIELD_H-144,d0         ; Leave 72 units at both vertical edges
        jsr     uniform                 ; Choose a patrol height
        addi.w  #72,d0                  ; Shift into the allowed band
        move.w  d0,A_TY(a2)             ; Remember the height
        moveq   #3,d1                   ; Begin with an upward step
        cmp.w   A_Y(a2),d0              ; Is the target higher?
        bgt.s   .up                     ; Keep climbing
        neg.w   d1                      ; Otherwise move down
.up:
        move.w  d1,A_VY(a2)             ; Store vertical speed
        move.w  #LA_SEEK,A_STATE(a2)    ; Head for the chosen height
        moveq   #120,d0                 ; Spread the first shots over 120 values
        jsr     uniform
        addq.w  #7,d0                   ; At least seven ticks of delay
        move.w  d0,A_SHOOT(a2)          ; Save the firing timer
        bra     .fire                   ; Join the normal fire check
.seek:
        move.w  A_TY(a2),d0             ; Target height
        sub.w   A_Y(a2),d0              ; Subtract current height
        addq.w  #2,d0                   ; Move -2 through 2 to 0 through 4
        cmpi.w  #4,d0                   ; Within two units?
        bhi.s   .move                   ; Keep travelling until close enough
        tst.w   A_VX(a2)                ; Did we choose a horizontal course?
        bne.s   .level                  ; Keep it if already moving
        moveq   #1,d0                   ; Otherwise start with a slow rightward patrol
        move.l  A_TX(a2),d1             ; Read target X
        cmp.l   d4,d1                   ; Is the goal to the right?
        bgt.s   .course
        neg.w   d0                      ; Patrol left instead
.course:
        move.w  d0,A_VX(a2)             ; Set the horizontal whole word
.level:
        clr.w   A_VY(a2)                ; Stop the initial climb or descent
        bsr     .delay                  ; Pick a patrol length
        move.w  #LA_PATROL,A_STATE(a2)  ; Begin searching on subsequent ticks
.move:
        add.l   A_VX(a2),d4             ; Apply horizontal travel
        add.l   A_VY(a2),d5             ; And vertical travel
        bra     .fire                   ; Check for a shot
.delay:
        move.w  #150,d0                 ; Choose from 150 possible intervals
        jsr     uniform
        addi.w  #30,d0                  ; Add a minimum of thirty ticks
        move.w  d0,A_TIMER(a2)          ; Save time to the next altitude change
        rts
.patrol:
        subq.w  #1,A_TIMER(a2)          ; Count down the patrol
        bpl.s   .advance                ; Keep the current altitude target
        moveq   #51,d0                  ; Select one of 51 adjustments
        jsr     uniform
        subi.w  #25,d0                  ; From -25 through +25
        add.w   A_TY(a2),d0             ; Offset the previous target
        cmpi.w  #12,d0                  ; Respect the lower flight margin
        bge.s   .ceiling                ; Already high enough
        moveq   #12,d0                  ; Clamp the goal above the bottom
.ceiling:
        cmpi.w  #FIELD_H-12,d0          ; Upper margin is twelve units too
        ble.s   .goal
        move.w  #FIELD_H-12,d0          ; Clamp below the top
.goal:
        move.w  d0,A_TY(a2)             ; Save the adjusted height
        bsr.s   .delay                  ; Choose the next delay
.advance:
        add.l   A_VX(a2),d4             ; Patrol continues sideways
        move.l  A_TY(a2),d0             ; Start with the target Y
        sub.l   d5,d0                   ; Distance to travel vertically
        beq.s   .capture                ; Already level, look for prey
        cmpi.l  #3*AI_ONE,d0            ; Limit the rise to three units
        ble.s   .descend                ; Smaller steps still need the lower check
        move.l  #3*AI_ONE,d0            ; Maximum climb
.descend:
        cmpi.l  #-3*AI_ONE,d0           ; Limit descent as well
        bge.s   .adjust                 ; Keep a step within range
        move.l  #-3*AI_ONE,d0           ; Maximum descent
.adjust:
        add.l   d0,d5                   ; Apply this tick's height change
.capture:
        bsr     ai_seek                 ; Use the old slot X for capture
        bra.s   .fire                   ; Join firing and animation
.selected:
        move.l  d4,d0                   ; Proposed lander X
        sub.l   A_X(a0),d0              ; Distance from the chosen walker
        bsr.s   .truncate               ; Ignore fractional separation
        beq.s   .drop                   ; Already aligned to a whole unit
        bmi.s   .increase               ; Lander is left of the person
        subi.l  #AI_ONE,d4              ; Move one unit left
        bra.s   .drop
.increase:
        addi.l  #AI_ONE,d4              ; Move one unit right
.drop:
        move.l  d5,d0                   ; Lander height
        subi.l  #24*AI_ONE,d0           ; Pickup point is 24 units below its centre
        sub.l   A_Y(a0),d0              ; Distance to the person's height
        bsr.s   .truncate               ; Truncate towards zero
        beq.s   .pickup                 ; Close enough to attach

; The two signs are deliberately handled differently here. A positive gap is
; capped at two. On the negative side the code keeps values at or below -2 and
; turns -1 into -2. The subtraction below turns a negative gap into a climb.
        bmi.s   .below                  ; Is the pickup point too low?
        cmpi.w  #2,d0                   ; Check for a long downward step
        ble.s   .shift                  ; Keep a smaller positive gap
        moveq   #2,d0                   ; Cap the drop at two
        bra.s   .shift
.below:
        cmpi.w  #-2,d0                  ; Compare the negative gap with -2
        ble.s   .shift                  ; Keep a gap of -2 or less
        moveq   #-2,d0                  ; A gap of -1 becomes -2
.shift:
        swap    d0                      ; Move the whole step to the upper word
        clr.w   d0                      ; Clear the fractional part
        sub.l   d0,d5                   ; Subtract the signed correction
        bra.s   .fire
.truncate:
        tst.l   d0                      ; Is the gap negative?
        bpl.s   .positive               ; Dropping the fraction works directly for positive gaps
        addi.l  #65535,d0               ; Bias negatives so -1.25 becomes -1 after truncation
.positive:
        swap    d0                      ; Extract the whole units
        tst.w   d0                      ; Return the zero and sign flags to the caller
        rts
.pickup:
        moveq   #SND_HUMANPICKUP,d0     ; Signal pickup
        jsr     sound_play              ; Play once on attachment
        move.w  #LA_CAPTURED,A_STATE(a2)  ; Begin the ascent on the next visit
        bra.s   .fire
.captured:
        cmpi.l  #(FIELD_H-24)*AI_ONE,d5  ; Is the lander near the ceiling?
        bge.s   .mutate                 ; Complete the abduction
        addi.l  #3*AI_ONE,d5            ; Lift the lander three units
        addq.w  #3,A_Y(a0)              ; Raise the passenger by the same amount
        move.w  #H_HOIST,A_STATE(a0)    ; A release now starts a fall
        bra.s   .fire
.mutate:
        move.w  #1,A_DEAD(a0)           ; The person is lost
        bsr     ai_defer                ; Schedule the live lander for conversion
        movea.l A_LINK(a2),a0           ; Recover its passenger pointer
        bsr     ai_release              ; Separate the pair
.fire:
        move.l  d4,d0                   ; Pass the proposed X
        bsr     ai_wrap                 ; Keep it inside the circular world
        move.l  d0,d4                   ; Retain the wrapped result
        sub.l   camera,d0               ; Measure from the view's left edge
        bpl.s   .test
        addi.l  #AI_WORLD,d0            ; Allow for a wrapped camera
.test:
        cmpi.l  #AI_VIEW,d0             ; Within one view width?
        bhs.s   .animate                ; Only count towards a shot in view
        subq.w  #1,A_SHOOT(a2)          ; One tick nearer firing
        bpl.s   .animate                ; Keep waiting
        moveq   #SND_LANDERSHOOT,d0     ; Choose the lander's firing cue
        bsr     ai_shoot                ; Create a projectile using the current slot
.animate:
        subq.w  #1,A_ANIM(a2)           ; Advance the animation timer
        bpl.s   .store                  ; Hold the previous pose
        move.w  #3,A_ANIM(a2)           ; Four ticks per frame
        move.w  A_FRAME(a2),d0          ; Read the animation step
        addq.w  #1,d0                   ; Advance once
        cmpi.w  #9,d0                   ; Nine positions in the cycle
        blo.s   .frame                  ; Keep 0 through 8
        moveq   #0,d0                   ; Wrap to zero
.frame:
        move.w  d0,A_FRAME(a2)          ; Save the full step
        moveq   #1,d1                   ; First half uses the original art
        cmpi.w  #5,d0                   ; Did we pass pose four?
        blo.s   .pose                   ; Use the step directly
        neg.w   d0                      ; Reverse the pose sequence
        addi.w  #9,d0                   ; Steps 5 through 8 become 4 through 1
        neg.w   d1                      ; Mirror the returning half
.pose:
        move.w  d0,A_POSE(a2)           ; Save the selected image
        move.w  d1,A_DIR(a2)            ; And its facing
.store:
        move.l  d4,A_X(a2)              ; Commit the proposed world X
        move.l  d5,A_Y(a2)              ; Commit the new height
        bra     ai_visible              ; Return visibility at that final position
