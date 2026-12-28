; Player and weapon simulation. All positions, slopes and collision spans
; stay in 16.16 Cocoa units until their final conversion for display.
        section code,code

; At the start of a life the camera is at zero. The two X coordinates
; therefore agree. A quarter of 768 leaves three quarters of the view ahead of
; a ship facing right.
player_setup:
        move.l  #192*65536,player_x     ; Start 192 units from the left of the view
        move.l  #192*65536,world_x      ; Same point on the planet
        move.l  #240*65536,player_y     ; Halfway up the full 480-unit view
        move.w  #1,direction            ; Positive X is right
        clr.l   camera                  ; Start at the world's origin
        clr.l   velocity                ; No horizontal travel yet
        clr.l   flight_slide            ; Cancel the previous turn's pan
        clr.l   flight_accel            ; Start accelerating from rest
        clr.w   thrusting               ; Use the idle exhaust
        clr.w   bomb                    ; Forget any bomb flash
        clr.w   hyper                   ; Begin fully assembled
        clr.w   laser_count             ; Discard shots from the last life
        clr.w   flight_hull             ; First of three hull shapes
        clr.w   flight_engine           ; Restart the exhaust cycle
        clr.w   flight_power_frame      ; Reset the powered pose
        clr.w   flight_idle_frame       ; Reset its coasting counterpart
        rts

; Wrap the 16.16 X in D0.L into the range 0 <= X < 6144. The caller
; can cross at most one seam per step, so a single correction suffices.
; Adding or subtracting a whole world leaves all 16 fractional bits alone.
flight_wrap:
        tst.l   d0                      ; Did we cross zero going left?
        bpl     .right                  ; Otherwise check the far end
        addi.l  #WORLD_W*65536,d0       ; Reappear the same distance from the right edge
        rts
.right:
        cmpi.l  #WORLD_W*65536,d0       ; 6144 itself belongs to the next copy
        blo     .out                    ; Inside the world already
        subi.l  #WORLD_W*65536,d0       ; For example 6144.5 becomes 0.5
.out:
        rts

; WCGlobals cubic with time substituted before evaluation.
; e = target - x, c = slope
; dx = (3t^2 - 2t^3)e + (t - 2t^2 + t^3)c
; dc = (6t - 6t^2)e - (4t - 3t^2)c
; Packed coefficients are (nearest Q16, signed Q32 residual). Apply the
; residual to the rounded high word. This keeps the camera from drifting
; appreciably even during a long series of thrust and coast transitions.
flight_coast:
        dc.w    306,12071,2416,-5302,15099,32401,10171,12268  ; t = .04, gentle response as the ship coasts
flight_turn:
        dc.w    679,31277,3474,29922,22177,25061,15021,-9752  ; t = .06, move the ship across the view
flight_power:
        dc.w    1191,11950,4438,-27942,28941,-19818,19713,14995  ; t = .08, quicker response under thrust

; One pair of words describes a coefficient. The first gives its main part and
; the second corrects the rounding error. A 68000 has a 16 by 16 multiply, so
; split the input into a signed high word and an unsigned fraction. Even -0.25
; splits this way, into -1 and 0.75.
; d0 = multiplicand, a0 = next pair of coefficients
; d0 = signed integer, d1 = signed low contribution in 1/65536 unit.
flight_product:
        move.l  d0,d1                   ; Keep the low word for the fraction
        move.l  d0,d2                   ; Make a second copy for the correction
        addi.l  #$8000,d2               ; Add half a unit before taking its high word
        swap    d2                      ; D2.W now holds the rounded input
        swap    d0                      ; D0.W holds the original signed high part
        move.w  (a0)+,d3                ; Read the main coefficient and advance one word
        muls.w  d3,d0                   ; Signed high part times that coefficient
        mulu.w  d3,d1                   ; The low 16 bits are always a positive weight or zero
        muls.w  (a0)+,d2                ; Scale the rounded input by the signed correction
        add.l   d2,d1                   ; Keep the correction with the fine part until we add
        rts

; Use one smoother for the camera slide and the throttle. It gives us both the
; next value and its slope. Very close to rest, rounding could keep the last
; few bits oscillating. Test both quantities before snapping to the target.
; d0 = target, d1 = old position, d2 = old slope, a0 = coefficients.
; Returns updated d1 = position, d2 = slope. At rest use the exact target.
flight_cubic:
        movem.l d4-d7,-(sp)
        move.l  d0,d4                   ; Keep the target in a spare register
        sub.l   d1,d4                   ; D4 is the error e used twice below
        move.l  d4,d3                   ; Test a copy without disturbing e
        addi.l  #24,d3                  ; Map the interval -24 through 23 onto 0 through 47
        cmpi.l  #48,d3                  ; An unsigned comparison catches both ends
        bhs     .move                   ; Outside that tiny interval, keep moving
        move.l  d2,d3                   ; Apply the same trick to the slope
        addi.l  #48,d3                  ; Shift -48 through 47 to start at zero
        cmpi.l  #96,d3                  ; 96 possible values
        bhs     .move                   ; Close but still moving too fast to settle
        move.l  d0,d1                   ; Land exactly on the target
        moveq   #0,d2                   ; No slope to carry forward
        bra     .out                    ; Both results are ready

; The four coefficient pairs in each table are in call order. Each call
; advances A0 by a pair. Keep the main result in D6 and the fine part in D7.
; Round once after combining the two products.
.move:
        move.l  d1,-(sp)                ; Park the old position while D1 holds products
        move.l  d2,d5                   ; D5 keeps the original slope c
        move.l  d4,d0                   ; First term uses the distance to go
        bsr     flight_product          ; Multiply e by the first coefficient
        move.l  d0,d6                   ; Start the main part of dx
        move.l  d1,d7                   ; Keep the remaining precision
        move.l  d5,d0                   ; Second term uses the slope
        bsr     flight_product          ; Multiply c by the second coefficient
        add.l   d0,d6                   ; Add the main contributions
        add.l   d1,d7                   ; Combine the fine parts before rounding
        addi.l  #$8000,d7               ; Add half a unit
        swap    d7                      ; Bring the rounded correction down
        ext.l   d7                      ; Extend its sign across all 32 bits
        add.l   d7,d6                   ; Complete the change in position
        add.l   d6,(sp)                 ; Add it to the saved position on the stack
        move.l  d4,d0                   ; Reuse the original error for dc
        bsr     flight_product          ; Third coefficient pulls the slope towards the goal
        move.l  d0,d6                   ; Start the slope change
        move.l  d1,d7                   ; Save its fine part too
        move.l  d5,d0                   ; Use the original slope again
        bsr     flight_product          ; Fourth coefficient supplies the damping
        sub.l   d0,d6                   ; Subtract this contribution in the slope equation
        sub.l   d1,d7                   ; Subtract its fine part too
        addi.l  #$8000,d7               ; Round the combined correction
        swap    d7                      ; Select the high word
        ext.l   d7                      ; A negative correction must stay negative
        add.l   d7,d6                   ; Finish dc
        move.l  d5,d2                   ; Recover the original slope
        add.l   d6,d2                   ; Return the updated slope in D2
        move.l  (sp)+,d1                ; Return the updated position in D1
.out:
        movem.l (sp)+,d4-d7
        rts

; Follow one tick of flight, from the controls to the shot.
;
; Imagine turning round while hovering over a mountain. The ship slides
; across the screen to give us room to see ahead, yet it stays over the
; same peak. We keep three distances so we can describe both movements.
;
;   camera     World X at the left edge of the view
;   player_x   Distance from that edge to the ship
;   world_x    Where enemies will find the ship in the 6144-unit world
;
; Each long holds a whole number in the top 16 bits and a fraction in
; the bottom 16. A step of one logical unit therefore adds 65536.
; Only the renderer converts the 768 units we can see to 320 pixels.
player_run:
        movem.l d4-d7/a2-a3,-(sp)       ; Save the caller's registers on the stack
        move.w  pressed,d4              ; D4 records keys pressed since the last sample
        move.w  held,d5                 ; Start with the controls still down
        or.w    d4,d5                   ; Include taps that ended before this tick

; A bomb reaches the enemies in view before we move the camera.
        clr.w   bomb                    ; Last tick's bomb has finished
        btst    #K_SMARTBOMB,d4         ; Did we press the bomb key this tick?
        beq     .throttle               ; Holding it down costs no further bombs
        movea.l current,a2              ; Each player has a separate supply
        tst.w   P_BOMBS(a2)
        beq     .throttle               ; Empty, so keep flying without a flash
        move.w  #1,bomb                 ; Record that a bomb went off this tick
        move.w  #$235,flash             ; The Copper will put this RGB value in colour 0
        jsr     ais_bomb                ; Explode visible enemies and spare the humans
        subq.w  #1,P_BOMBS(a2)          ; Spend one even if there was nothing to hit

; WCPlayer samples thrust before a flip. If we press thrust, flip and
; fire together, the engine still aims the old way for this tick. The
; shot leaves the newly turned nose. Keep that first choice in D6.
.throttle:
        moveq   #0,d0                   ; Tell the sound routine we are coasting for now
        moveq   #0,d6                   ; Coasting eases the speed towards zero
        btst    #K_THRUST,d5            ; Both a tap and a held key supply thrust
        beq     .engine
        moveq   #1,d0                   ; Bring the engine sound up to full flying volume
        move.l  #30*65536,d6            ; Aim for 30 logical units per tick to the right
        tst.w   direction               ; +1 faces right and -1 faces left
        bpl     .engine                 ; Keep the positive target when facing right
        neg.l   d6                      ; Aim for the same speed to the left
.engine:
        move.w  d0,thrusting            ; The flame and the acceleration curve need this too
        jsr     sound_thrust            ; D6 keeps the target across the call

; World Y increases upwards. The 68000 stores the high word first, so
; a word access at player_y reaches the whole units. Adding five here
; moves five units and leaves the fractional word at player_y+2 alone.
        btst    #K_UP,d5                ; Up wins if both directions are pressed
        beq     .down
        cmpi.w  #390,player_y           ; Is there room for another climb?
        bge     .flip                   ; Leave space for the hull under the score panel
        addq.w  #5,player_y             ; Climb one step
        bra     .flip                   ; Skip the dive test
.down:
        btst    #K_DOWN,d5
        beq     .flip                   ; Neither key, so keep this height
        cmpi.w  #13,player_y            ; From 13 a dive leaves the centre at 8
        blt     .flip                   ; Any lower would put the hull beyond the bottom
        subq.w  #5,player_y             ; Dive one step
.flip:
        btst    #K_FLIP,d4              ; Use fresh presses so a held key turns us only once
        beq     .dest
        neg.w   direction               ; Swap +1 and -1 before choosing the new view
.dest:
        move.l  #192*65536,d7           ; Facing right, aim a quarter of the way across
        tst.w   direction
        bpl     .jump                   ; That leaves three quarters ahead of the nose
        move.l  #576*65536,d7           ; Facing left, put that space on the other side

; Hyperspace picks a new stretch of terrain and a height within
; the playfield. Land on the chosen side of the view immediately, so
; the ordinary slide below has no distance left to cover.
.jump:
        btst    #K_HYPER,d4
        beq     .slide                  ; Ordinary flight keeps the old camera and momentum
        move.w  #WORLD_W,d0             ; uniform takes an exclusive upper limit
        jsr     uniform                 ; D0 now holds a whole number from 0 to 6143
        swap    d0                      ; Exchange words to put it above 16 zero fraction bits
        move.l  d0,camera               ; Start the new view at this world X
        clr.l   velocity                ; Discard travel carried into the jump
        clr.l   flight_accel            ; Forget how quickly the speed was changing
        clr.l   flight_slide            ; Stop any pan still in progress
        move.l  d7,player_x             ; Start at the anchor for the new facing
        move.w  #FIELD_H-36,d0          ; Reserve 18 units at each edge
        jsr     uniform                 ; Pick a height from 0 to 365
        addi.w  #18,d0                  ; Shift the range up to 18 through 383
        swap    d0                      ; Convert the height to 16.16 as we did for X
        move.l  d0,player_y
        moveq   #DB_PLAYER,d0           ; Rebuild the hull from pieces of the player image
        moveq   #15,d1                  ; Half a second at 30 ticks per second
        tst.w   direction
        bpl     .entry                  ; Positive duration uses the right-facing image
        neg.w   d1                      ; A negative sign asks fx_append to mirror the pieces
.entry:
        move.w  player_x,d2             ; The effect needs only whole screen coordinates
        move.w  player_y,d3
        bsr     fx_slices               ; Queue the pieces at the new position
        move.w  #1,hyper                ; Later ticks run the effects until reassembly ends

; Suppose we turn left. The ship slides right on screen from 192
; to 196. Moving the camera left by 4 keeps camera + player_x unchanged.
; The mountain stays under the ship even as both move across the screen.
.slide:
        move.l  d7,d0                   ; Aim for 192 or 576 according to the new facing
        move.l  player_x,d1             ; Start at the ship's current place on screen
        move.l  flight_slide,d2         ; Carry the speed of the slide into this tick
        lea     flight_turn(pc),a0      ; Select the curve for a turn
        bsr     flight_cubic            ; D1 returns the new X and D2 the new slide speed
        move.l  d2,flight_slide         ; Continue from that speed on the next tick
        move.l  player_x,d0             ; Memory still holds the old X, 192 in our example
        sub.l   d1,d0                   ; Old minus new gives 192 - 196 = -4
        add.l   d0,camera               ; Move the left edge 4 units to the left
        move.l  d1,player_x             ; Now we can replace the old X with 196

; Use the same curve routine a second time. This time the value we
; change is the ship's speed over the ground. Its slope is acceleration.
        move.l  d6,d0                   ; Recover the target chosen before the flip
        move.l  velocity,d1             ; How fast are we travelling now?
        move.l  flight_accel,d2         ; How quickly is that speed changing?
        lea     flight_power(pc),a0     ; Under power the engine responds faster
        tst.w   thrusting
        bne     .accelerate             ; Stay with the powered curve
        lea     flight_coast(pc),a0     ; Let the ship slow down more gently
.accelerate:
        bsr     flight_cubic            ; D1 now holds velocity and D2 acceleration
        move.l  d2,flight_accel         ; Keep both for the next tick
        move.l  d1,velocity

; match_play will advance the camera by this velocity after we return.
; We need the ship's world position now so the people we carry can follow.
        move.l  player_x,d0             ; Distance from the left edge of the view
        add.l   camera,d0               ; Recover world X after the pan
        add.l   d1,d0                   ; Include this tick's travel over the terrain
        bsr     flight_wrap             ; Crossing either end brings us back at the other
        move.l  d0,world_x              ; Enemies and passengers use the wrapped position
        btst    #K_FIRE,d4              ; Test D4 so each press fires just one shot
        beq     .cargo
        bsr     laser_create            ; Start at the new nose, even on the tick of a flip
.cargo:
        jsr     ais_cargo               ; Carry the humans along or deliver them to the ground
        tst.w   hyper
        bne     .laser                  ; The pieces stand in for the hull during reassembly
        bsr     player_draw             ; Queue the hull and its flame
.laser:
        bsr     laser_step              ; Advance the beams. A jump then discards them all
        movem.l (sp)+,d4-d7/a2-a3       ; Give the caller its registers back
        rts

; Sprite pivots in the artwork include the exhaust offset.

; The hull changes every fourth tick. The exhaust runs backwards through its
; three shapes every other tick. Keep separate poses for thrust and idle so
; switching flames can pick up where each left off.
player_draw:
        move.w  frame+2,d0              ; Low word of the long animation clock
        andi.w  #3,d0                   ; Remainder on division by four
        bne     .engine                 ; Leave the hull alone for three ticks
        addq.w  #1,flight_hull          ; Next hull shape
        cmpi.w  #3,flight_hull          ; Past poses 0, 1 and 2?
        blo     .engine                 ; Still a valid pose
        clr.w   flight_hull             ; Wrap to the first
.engine:
        btst    #0,d0                   ; Test the same clock for an odd tick
        bne     .draw                   ; Hold the flame for another tick
        subq.w  #1,flight_engine        ; Step backwards
        bpl     .set                    ; Zero is still a valid frame
        move.w  #2,flight_engine        ; Wrap -1 to the last frame
.set:
        tst.w   thrusting               ; Which flame gets this step?
        beq     .idle                   ; Coasting advances the idle set
        cmpi.w  #LEVEL_CLEAR,state      ; During wave clear also advance the idle set
        beq     .idle
        move.w  flight_engine,flight_power_frame  ; Remember the powered frame
        bra     .draw
.idle:
        move.w  flight_engine,flight_idle_frame  ; Remember the idle frame
.draw:
        move.w  direction,d0            ; +1 selects the hull and -1 its mirror
        move.w  flight_hull,d1          ; Choose the animated shape
        move.w  player_x,d2             ; Whole X of its centre
        move.w  player_y,d3             ; Whole Y of its centre
        jsr     sprite                  ; Queue the hull first
        moveq   #DB_IDLE,d0             ; Start with the coasting image
        move.w  flight_idle_frame,d1    ; Use its saved pose
        tst.w   thrusting               ; Is the engine under power?
        beq     .orient                 ; Keep the short flame if coasting
        moveq   #DB_THRUST,d0           ; Choose the longer exhaust
        move.w  flight_power_frame,d1   ; Use the powered pose
.orient:
        tst.w   direction               ; Check the hull orientation
        bpl     .flame                  ; Use the original artwork facing right
        neg.w   d0                      ; Negative ID selects the mirror
.flame:
        move.w  player_x,d2             ; Reuse the hull centre for the exhaust
        move.w  player_y,d3             ; The pivot supplies the displacement
        jmp     sprite                  ; Queue the flame and return

; Nine active poses and at most one new shot before expiry.

; Record the muzzle in screen coordinates only once. A shot keeps its original
; direction and height when the ship turns or climbs.
laser_create:
        moveq   #SND_LASER,d0           ; Select the laser sample
        jsr     sound_play              ; Start the sound on the firing tick
        move.w  laser_count,d0          ; Index of the first unused beam
        mulu.w  #L_SIZE,d0              ; Turn that index into a byte offset
        lea     lasers,a0               ; Base of the ten slots
        adda.w  d0,a0                   ; A0 points at the new record
        addq.w  #1,laser_count          ; Include it in this tick's laser_step
        move.w  direction,L_DIR(a0)     ; Freeze the firing direction
        move.l  #21*65536,d0            ; Right-facing muzzle offset
        tst.w   direction               ; Which end is the nose?
        bpl     .nose                   ; Keep +21 for right
        neg.l   d0                      ; Use -21 for left
.nose:
        add.l   player_x,d0             ; Measure from the ship's centre
        move.l  d0,L_NOSE(a0)           ; Keep the fractional muzzle position
        move.l  player_y,d0             ; Begin at the hull's height
        subi.l  #$58000,d0              ; $58000 is 5.5 units below centre
        move.l  d0,L_Y(a0)              ; Save that height for all nine poses
        clr.w   L_POSE(a0)              ; Start the beam at age zero
        clr.w   L_HIT(a0)               ; Clear any old hit flag
        addq.w  #1,laser_cycle          ; Advance the colour sequence
        cmpi.w  #24,laser_cycle         ; Six colours times four shots
        blo     .color
        clr.w   laser_cycle             ; Start the cycle again
.color:
        move.w  laser_cycle,d0          ; Take the shot number within the cycle
        lsr.w   #2,d0                   ; Four consecutive shots share one colour
        move.w  d0,L_COL(a0)            ; Store the index before adding the first ink
        rts

; Preserve order so all beams see the same collision candidates.

; A2 reads the old list and A3 writes the survivors. The write pointer can
; fall behind but can never overtake the reader. An expired beam therefore
; leaves no gap and we never overwrite an untested shot.
laser_step:
        move.w  laser_count,d4          ; How many shots were present?
        beq     .out                    ; Avoid starting DBRA with an empty list
        subq.w  #1,d4                   ; Set up one pass per original shot
        lea     lasers,a2               ; Start reading at the first slot
        movea.l a2,a3                   ; The first survivor goes here too
        clr.w   laser_count             ; Rebuild the count as we go
.loop:
        movea.l a2,a0                   ; Pass this beam in A0
        bsr     laser_run               ; Advance it and queue its dashes
        tst.w   d0                      ; Did it survive?
        beq     .skip                   ; Leave A3 here for the next live one
        addq.w  #1,laser_count          ; Count the surviving beam
        cmpa.l  a2,a3                   ; Is it already in the right slot?
        beq     .same                   ; No copy until the first gap
        move.l  (a2),(a3)               ; Move all 24 bytes, starting with X
        move.l  4(a2),4(a3)             ; Height
        move.l  8(a2),8(a3)             ; Collision width
        move.l  12(a2),12(a3)           ; Direction and pose
        move.l  16(a2),16(a3)           ; Colour and high half of nose X
        move.l  20(a2),20(a3)           ; Low half and hit flag
.same:
        lea     L_SIZE(a3),a3           ; Advance the output only for a survivor
.skip:
        lea     L_SIZE(a2),a2           ; Advance the input on every pass
        dbra    d4,.loop                ; Visit each original record once
        tst.w   hyper                   ; Did we jump while firing?
        beq     .out                    ; Otherwise keep the compacted list
        clr.w   laser_count             ; No shots survive a jump
.out:
        rts

; a0 = laser. Advance, queue the visible dashes and glowing tip, return
; d0.w = 1 while alive. The same routine drives the rescue demonstration.
laser_run:
        move.w  L_POSE(a0),d0           ; Read the pose before incrementing it
        cmpi.w  #9,d0                   ; Ages 0 through 8 get a picture
        blo     .step                   ; Continue with a live shot
        moveq   #0,d0                   ; Zero asks the caller to discard it
        rts
.step:
        movem.l d4-d5/d7/a2-a3,-(sp)
        movea.l a0,a2                   ; Keep the beam while A0 becomes a queue pointer
        addq.w  #1,L_POSE(a2)           ; Prepare next tick's age
        move.w  d0,d4                   ; Distance depends on this tick's age
        mulu.w  #42,d4                  ; Travel 42 units per step
        swap    d4                      ; Put the distance in the 16.16 high word
        tst.w   L_DIR(a2)               ; Did we fire left?
        bpl     .right                  ; Keep a positive displacement
        neg.l   d4                      ; Mirror the travel
.right:
        add.l   L_NOSE(a2),d4           ; D4 is now the moving origin of the dashes
        cmpi.w  #6,d0                   ; Only seven distinct shapes are needed
        blo     .pose                   ; Use the early poses directly
        bhi     .last                   ; Reuse the final pose after tick six
        addq.w  #1,L_COL(a2)            ; Change colour once on entering pose six
        cmpi.w  #6,L_COL(a2)            ; Have we left the normal six colours?
        blo     .last
        subq.w  #6,L_COL(a2)            ; Subtract six so even a white demo shot wraps
.last:
        moveq   #6,d0                   ; Hold the last shape for the final three steps
.pose:
        mulu.w  #20,d0                  ; Each pose has 4 + 8 times 2 bytes
        lea     laser_poses(pc),a3      ; Find the shape table relative to the code
        adda.w  d0,a3                   ; Advance to this pose
        move.l  (a3)+,d0                ; Read its width and leave A3 at the dash pairs
        move.l  d0,L_WIDTH(a2)          ; Keep the full width for collision tests
        move.l  d4,L_X(a2)              ; Rightward shots begin at the moving origin
        tst.w   L_DIR(a2)               ; Which side does the beam occupy?
        bpl     .draw
        sub.l   d0,L_X(a2)              ; Leftward beams extend back by their width
.draw:
        addi.l  #$8000,d4               ; Round only the drawing origin
        swap    d4                      ; D4.W now holds a whole screen coordinate
        ; Reserve all eight spans together. A beam keeps a single Y,
        ; so the middle two words of every span share a longword.
        movea.l nextDot,a0              ; Start of free space in the stripe queue
        cmpa.l  #dotsEnd-8*8,a0         ; Eight records of eight bytes must fit
        bhi     .full                   ; Draw all the dashes or none of them
        move.w  L_Y(a2),d5              ; Take the whole part of the height
        swap    d5                      ; Put it in the first word of a long
        move.w  L_COL(a2),d5            ; Colour index goes in the second word
        addq.w  #1,d5                   ; Inks start at red, one above black
        moveq   #0,d3                   ; Prepare a zero-extended byte length
        moveq   #7,d7                   ; Eight runs in a shape
        tst.w   L_DIR(a2)               ; Check which way to walk from the origin
        bmi     .reverse                ; Reflect each run for a leftward beam
.forward:
        moveq   #0,d0                   ; Clear the upper bits of the next offset
        move.b  (a3)+,d0                ; Distance from the origin
        move.b  (a3)+,d3                ; Opaque length of this dash
        add.w   d4,d0                   ; Convert the offset to a screen X
        move.w  d0,(a0)+                ; Queue X
        move.l  d5,(a0)+                ; Queue Y and ink in a single store
        move.w  d3,(a0)+                ; The width completes the record
        dbra    d7,.forward             ; Continue through the tip
        bra     .tip                    ; Share the white highlight code

; Reflect the whole interval. A dash covering offsets 3 and 4 has offset 3 and
; length 2. Its mirror runs from -5 up to, but excluding, -3. The renderer
; always wants the left edge first.
.reverse:
        moveq   #0,d0                   ; Make an unsigned offset
        move.b  (a3)+,d0                ; Read this dash's start
        move.b  (a3)+,d3                ; Read its length
        add.w   d3,d0                   ; Find the far boundary
        neg.w   d0                      ; Reflect that boundary to get the new left edge
        add.w   d4,d0                   ; Add the moving origin
        move.w  d0,(a0)+                ; Queue the reflected X
        move.l  d5,(a0)+                ; Y and colour stay unchanged
        move.w  d3,(a0)+                ; So does the length
        dbra    d7,.reverse             ; Reflect all eight spans
.tip:
        move.w  #COL_WHITE,-4(a0)       ; Four bytes back is the last stripe's ink
        move.l  a0,nextDot              ; Publish the completed group
        bra     .live
.full:
        jsr     queue_full              ; Record the drawing overflow
.live:
        movem.l (sp)+,d4-d5/d7/a2-a3
        moveq   #1,d0                   ; The simulation still has a live shot
        rts

; First long is the precise collision width. Then eight (offset,length)
; pairs from the two scaled 15-dot WCLaser strips, body and white tip.
; The two strips use the opaque spans [0,2) [4,6) [8,11) [14,15).
laser_poses:
        dc.l    $264000                 ; First collision width is 38.25 units
        dc.b    0,2,3,2,6,2,11,1,14,1,16,2,20,12,32,6  ; Last pair starts the white tip at 32, length 6
        dc.l    $444000                 ; Second pose spans 68.25 units
        dc.b    0,3,6,3,12,5,21,4,27,2,31,3,37,25,62,6
        dc.l    $840000
        dc.b    0,9,18,9,36,14,63,8,74,3,80,4,89,37,126,6
        dc.l    $750000                 ; Pose three contracts to 117 units
        dc.b    0,5,9,5,18,7,32,6,42,3,49,6,61,50,111,6
        dc.l    $9e4000
        dc.b    0,8,15,8,30,11,53,8,66,5,75,8,90,62,152,6
        dc.l    $bc4000
        dc.b    0,9,18,9,36,14,63,10,79,6,90,9,107,75,182,6
        dc.l    $d80000                 ; Full length is 216 units
        dc.b    0,11,21,11,42,16,74,11,91,7,104,9,123,87,210,6  ; The tip occupies the last six units

        section vars,bss
flight_slide:       ds.l 1              ; Rate of change of the ship's screen X
flight_accel:       ds.l 1              ; Rate of change of its world velocity
flight_hull:        ds.w 1              ; Current hull pose
flight_engine:      ds.w 1              ; Shared three-step exhaust counter
flight_power_frame: ds.w 1              ; Last pose chosen under thrust
flight_idle_frame:  ds.w 1              ; Last pose chosen at idle
laser_cycle:        ds.w 1              ; Shot number modulo 24
laser_count:        ds.w 1              ; Active prefix of the array below
lasers:             ds.b 10*L_SIZE      ; Space for nine live shots and one new arrival
