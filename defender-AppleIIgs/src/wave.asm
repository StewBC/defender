                        copy    src/globals.asm

WAVE                    START
                        using   VARIABLES

; Allocation is monotonic for one life. A kill cannot bring forward
; the next group, reuse its slot or truncate an earlier explosion.
; zAlive counts landers and mutants already here. zPending counts
; the rest. Of that second group, zQueuedMutants tells us how many
; will arrive as mutants. Count each enemy just once towards a clear.
waveInit                entry
                        stz     zGone                                          ; The new game starts with an intact planet
                        stz     zDebris                                        ; No pieces of the old ground left to move
                        stz     zMutants                                       ; No hunters yet
                        stz     zQueuedMutants                                 ; All scheduled arrivals are ordinary landers
                        lda     #1                                             ; Start on attack wave one
                        sta     zWave
                        lda     #LANDERS                                       ; Three groups of five landers
                        sta     zPending                                       ; All fifteen are still waiting to enter
                        lda     #12414                                         ; Start from the same roll every game
                        sta     zRandom                                        ; This sequence sets courses and positions
                        lda     #10                                            ; Place ten walkers on the ground
                        sta     zHumans
                        lda     #$1234                                         ; Keep enemy firing times on a separate sequence
                        sta     zFireSeed
                        rts

; Surviving mutants enter together with the first group after death.
; Spread a full planetless wave around the world, one sector per slot.
mutantOffset            dc      i2'180,-160,490,-480,810,-800,1130,-1120,650,-640,970,-960,330,-320,1290'
spawnMutant             ldx     zSpawnEnd                                      ; First unused word in the shared tables
                        jsr     rollByte                                       ; Vary the entry point within this sector
                        and     #63                                            ; Allow an extra 0..63 pixels to the right
                        clc
                        adc     mutantOffset,x                                 ; Select the sector by slot
                        clc
                        adc     zShipWorld                                     ; Centre the spread on the player's world X
                        jsr     wrapX                                          ; Save the position, wrapping across either edge
                        lda     #PLAY_TOP+8                                    ; Start eight rows below the top of play
                        sta     sprY,x
                        jsr     initMutant                                     ; Choose the mutant art and firing delay
                        lda     #ARRIVING                                      ; Show the arrival before letting it hunt
                        sta     landState,x
                        lda     #44                                            ; 22 poses at two updates apiece
                        sta     sprTimer,x
                        inc     zSpawnEnd
                        inc     zSpawnEnd                                      ; Reserve this slot by advancing one word
                        inc     zAlive                                         ; One more enemy in the world
                        dec     zPending                                       ; One fewer still to come
                        rts

spawnOffset             dc      i2'125,360,945,-900,-210'                      ; One sector per lander in a group of five
spawnWave               lda     zQueuedMutants                                 ; Are any of those due to arrive mutants?
                        beq     swLanders                                      ; Skip straight to the regular group
swMutant                jsr     spawnMutant                                    ; Place one hunter and advance zSpawnEnd
                        jsr     entrySound                                     ; Announce entry only if the centre is visible
                        inx
                        inx                                                    ; Bring X up to the first unused slot
                        dec     zQueuedMutants                                 ; One fewer queued mutant
                        bne     swMutant                                       ; Bring all returning mutants in together
                        lda     zPending                                       ; Any ordinary landers left to place?
                        beq     swDone                                         ; Mutants alone leave the baiter clock running
; Schedule runs later this update, so lander entry wins a tie.
swLanders               lda     #BAITER_DELAY+1                                ; Allow for the countdown later in this update
                        sta     zBaitDue                                       ; Give the player eight more seconds
                        ldx     zSpawnEnd                                      ; Start beyond the last allocated slot
                        ldy     #0                                             ; Begin with the first of five sector offsets
swNext                  phy                                                    ; Save our place in the group on the stack
                        jsr     rollByte                                       ; Vary the position within this sector
                        and     #31                                            ; Spread the arrivals over 32 possible pixels
                        clc
                        adc     spawnOffset,y                                  ; Add the signed offset for this member
                        clc
                        adc     zShipWorld                                     ; Base the new position on the ship
                        jsr     wrapX                                          ; Wrap the result and save it in sprX
                        jsr     entrySound                                     ; Let a visible arrival announce the group
                        lda     #PLAY_TOP+8                                    ; Enter at row 40
                        sta     sprY,x
                        jsr     chooseCourse                                   ; Choose a target height and sideways speed
                        jsr     resetFire                                      ; Start a separate countdown to the first shot
                        lda     #ARRIVING                                      ; Assemble before beginning the approach
                        sta     landState,x
                        lda     #44                                            ; Give every member the same 44 updates
                        sta     sprTimer,x
                        ply                                                    ; Recover the group index saved by PHY
                        inx
                        inx                                                    ; Next slot in the actor tables
                        inc     zAlive                                         ; Count the lander even while it assembles
                        dec     zPending                                       ; Take it out of the waiting group
                        beq     swDone                                         ; A partial group can finish here
                        iny
                        iny                                                    ; Next word in the five-entry offset table
                        cpy     #GROUP_SIZE*2                                  ; Have we placed five?
                        bcc     swNext
                        lda     #GROUP_DELAY                                   ; More are due in eight seconds
                        sta     zArrival                                       ; Keep their timer separate from the active group
swDone                  stx     zSpawnEnd                                      ; Record the first free slot for next time
                        rts

; Use the high byte of a 16-bit LCG. Fixed seed for replayable flights.
rollByte                lda     zRandom                                        ; Read the previous seed
                        asl     a
                        asl     a                                              ; Two shifts multiply it by four
                        clc
                        adc     zRandom                                        ; Add the original to get five times the seed
                        inc     a                                              ; Add one even if the seed was zero
                        sta     zRandom                                        ; Save all 16 bits for the next roll
                        xba                                                    ; Exchange bytes to get at the high eight bits
                        and     #255                                           ; Return a value from 0 through 255
                        rts

; Speeds are in sixths of a pixel per refresh (3x art, 30 -> 60 Hz).
chooseCourse            stz     goalThird,x                                    ; Start a fresh patrol without an old fraction
                        jsr     rollByte                                       ; Pick the initial altitude
                        and     #127                                           ; Take seven bits for 128 possible rows
                        clc
                        adc     #PLAY_TOP+12                                   ; Allow twelve rows of space under the HUD
                        sta     landGoal,x                                     ; Head for a top row between 44 and 171
                        jsr     rollByte                                       ; Choose the horizontal motion separately
                        ldy     #-3                                            ; Start with half a pixel left per update
                        cmp     #85                                            ; Lowest third of the rolls?
                        bcc     ccSet
                        ldy     #0                                             ; Middle third approaches vertically
                        cmp     #171                                           ; Keep this speed for rolls 85..170
                        bcc     ccSet
                        ldy     #3                                             ; The remaining rolls go right
ccSet                   tya                                                    ; Store through A using the slot in X
                        sta     landDX,x                                       ; Keep that speed on the way to patrol height
                        lda     #APPROACH                                      ; Begin the approach once assembly has finished
                        sta     landState,x
                        rts

; Advance the existing actors before adding a new group. This way
; the newcomers keep a full first frame of their arrival animation.
waveStep                entry
                        jsr     bomberStep                                     ; Move the formations and age their bombs
                        jsr     swarmStep                                      ; Handle pod releases and swarmer flight
                        jsr     moveBaiters                                    ; Steer any baiters that are already here
                        ldx     #0                                             ; Now examine the landers and mutants
                        cpx     zSpawnEnd                                      ; Has a slot been used yet?
                        beq     wsSchedule                                     ; A new life can still be waiting for its first group
wsNext                  lda     landState,x                                    ; Get this enemy's state
                        beq     wsSkip                                         ; Skip a slot whose burst has finished
                        cmp     #ARRIVING                                      ; Still assembling?
                        beq     wsEntry
                        cmp     #EXPLODING                                     ; Breaking up instead?
                        beq     wsBurst
                        cmp     #HUNT                                          ; A converted lander hunts the player
                        beq     wsHunt
                        jsr     flyLander                                      ; Pass any other live state to the lander logic
                        bra     wsSkip
wsHunt                  jsr     flyMutant                                      ; Use the same slot but different flight rules
                        bra     wsSkip
wsBurst                 dec     sprTimer,x                                     ; Count down the explosion
                        bne     wsSkip                                         ; Still some fragments to display
                        stz     landState,x                                    ; Retire the slot without making it reusable
                        bra     wsSkip
wsEntry                 dec     sprTimer,x                                     ; Count down the arrival
                        bne     wsSkip                                         ; Wait for all the pieces to arrive
                        inc     landState,x                                    ; ARRIVING plus one gives APPROACH
                        lda     mutantFrame,x                                  ; Did we assign mutant art to this enemy?
                        beq     wsSkip                                         ; An ordinary lander keeps APPROACH
                        lda     #HUNT                                          ; A mutant starts in pursuit instead
                        sta     landState,x
wsSkip                  inx
                        inx                                                    ; Next word in all the actor tables
                        cpx     zSpawnEnd                                      ; Stop after the last allocated slot
                        bcc     wsNext
wsSchedule              lda     zArrival                                       ; When is the next group due?
                        beq     wsProject                                      ; Zero means no group is scheduled
                        dec     zArrival                                       ; One less update until entry
                        bne     wsProject                                      ; Leave the existing enemies in flight
                        jsr     spawnWave                                      ; Bring in a group before projecting the scene

; Signed screen coordinates retain partial sprites through the seam.
; Collision and drawing both use this update's camera and positions.
wsProject               jsr     projectActors                                  ; Project the slots up through the swarmers
                        lda     zFrame                                         ; Use the common animation clock
                        and     #7                                             ; Low three bits are zero every eighth update
                        bne     wsDone                                         ; Keep the same lander pose between changes
                        lda     zLanderFrame                                   ; Current pair of drawing routines
                        clc
                        adc     #4                                             ; Step over two addresses, one per alignment
                        cmp     #36                                            ; Nine lander poses take 36 bytes
                        bcc     wsFrame
                        lda     #0                                             ; Wrap back to the first pose
wsFrame                 sta     zLanderFrame                                   ; All landers share this animation
wsDone                  rts

projectActors           entry
                        ldx     #0                                             ; Begin at the first lander
; Baiter slots are above zSwarmEnd. Entering here with one of
; those indices projects just that slot and advances X by two.
projectSlot             entry
wsView                  lda     sprX,x                                         ; Read the left edge in world space
                        sec
                        sbc     zCamX                                          ; Subtract the camera to get a screen position
                        bcs     wsPositive                                     ; No borrow, so the distance is nonnegative
                        adc     #WORLD_W                                       ; Carry clear, add one world across the seam
wsPositive              cmp     #WORLD_W/2                                     ; Which copy lies closer to the camera origin?
                        bcc     wsSave                                         ; Keep the nearer positive distance
                        sbc     #WORLD_W                                       ; Show the far half as negative positions
wsSave                  sta     sprView,x                                      ; A sprite at -1 can still have pixels on screen
                        inx
                        inx                                                    ; Advance to the next two-byte slot
                        cpx     zSwarmEnd                                      ; This also covers the human and bomber slots
                        bcc     wsView                                         ; Stop at the end of the swarmer list
                        rts

flyLander               cmp     #HOIST                                         ; Is a human already attached?
                        bne     flSearch
                        jmp     liftHuman                                      ; Climb towards the ceiling with the passenger
flSearch                cmp     #DESCEND                                       ; On the way to a reserved walker?
                        beq     goDown
                        cmp     #PATROL                                        ; Or already patrolling at the chosen height?
                        beq     patrolStep
                        lda     #3                                             ; Approach at three sixths of a pixel per update
                        jsr     seekHeight                                     ; Move towards the goal, leaving zero set on arrival
                        bne     drift                                          ; Keep drifting during the approach
                        inc     landState,x                                    ; APPROACH becomes PATROL
                        lda     landDX,x                                       ; Did we arrive with some sideways motion?
                        bne     flTimer                                        ; Keep that speed if we did
                        jsr     rollByte                                       ; A vertical arrival now needs a direction
                        and     #2                                             ; Keep one bit, giving either zero or two
                        dec     a                                              ; Turn that into -1 or +1
                        sta     landDX,x                                       ; Patrol slowly at one sixth of a pixel
flTimer                 jsr     resetJitter                                    ; Set the first change of patrol height
                        bra     drift                                          ; Start the sideways step right away
goDown                  jmp     intercept                                      ; Move towards the walker instead of patrolling

; Change the patrol destination at intervals of one to six seconds.
resetJitter             jsr     rollByte                                       ; Choose a delay in original 30 Hz ticks
                        cmp     #150                                           ; Keep one of 150 possible intervals
                        bcs     resetJitter
                        asl     a                                              ; Double for the 60 Hz clock
                        adc     #60                                            ; CMP left carry clear, add a one-second minimum
                        sta     sprTimer,x                                     ; Wait 60..358 updates
                        rts
patrolStep              dec     sprTimer,x                                     ; Is it time to change the patrol height?
                        bne     ptMove
                        jsr     resetJitter                                    ; Schedule the next change
                        jsr     patrolGoal                                     ; Shift the existing goal up or down
ptMove                  lda     #3                                             ; Move at half a pixel per update
                        jsr     seekHeight
                        jsr     checkHumans                                    ; Look straight down for an available walker
                        lda     landState,x                                    ; Did the search reserve somebody?
                        cmp     #DESCEND
                        beq     dxDone                                         ; Stop drifting the moment we pick a target
drift                   lda     landDX,x                                       ; Take the usual horizontal step

; Add a signed speed to the part of a pixel carried over from last
; time. For example, 4 sixths plus 3 makes a one-pixel step right
; with 1 sixth left over. Going left can borrow a pixel instead.
moveX                   clc
                        adc     landFrac,x                                     ; Combine the new and saved sixths
                        bmi     dxLeft                                         ; A negative remainder takes a step to the left
                        cmp     #6                                             ; Do we have a whole pixel to the right?
                        bcc     dxSave                                         ; Otherwise save the fraction and stay here
                        sbc     #6                                             ; Spend six sixths for one pixel
                        sta     landFrac,x                                     ; Keep the extra sixths
                        lda     sprX,x
                        inc     a                                              ; Advance one column
                        bra     wrapX                                          ; Share the wrap test with a leftward step
dxLeft                  clc
                        adc     #6                                             ; Borrow six sixths
                        sta     landFrac,x                                     ; The remainder is back in 0..5
                        lda     sprX,x
                        dec     a                                              ; Pay for the borrow by moving left
wrapX                   entry
                        bpl     dxHigh                                         ; Check first for a step left of world zero
                        clc
                        adc     #WORLD_W                                       ; Continue from the far right
dxHigh                  cmp     #WORLD_W                                       ; Past the right edge instead?
                        bcc     dxWorld
                        sbc     #WORLD_W                                       ; Carry is set, subtract the world width
dxWorld                 sta     sprX,x                                         ; Keep the wrapped world X
dxDone                  rts
dxSave                  sta     landFrac,x                                     ; Remember a partial step until next time
                        rts

; Cocoa's -25..25 display pixels are thirds of an atlas pixel. Carry
; the signed remainder across rolls. Only round for the motion target.
patrolGoal              jsr     rollByte                                       ; Start with a fresh roll
                        and     #63                                            ; Try a number from 0 to 63
                        cmp     #51                                            ; Keep all 51 possible changes
                        bcs     patrolGoal
                        sec
                        sbc     #25                                            ; Shift to -25..25 thirds of a pixel
                        clc
                        adc     goalThird,x                                    ; Include the fraction from the last roll
                        ldy     landGoal,x                                     ; Keep the whole destination row in Y
ptUp                    cmp     #-1                                            ; Less than minus one third?
                        bpl     ptDown                                         ; Already close enough on the upward side
                        dey                                                    ; Lift the goal one whole row
                        clc
                        adc     #3                                             ; Put three thirds back into the remainder
                        bra     ptUp                                           ; Repeat until no higher step is needed
ptDown                  cmp     #2                                             ; Two thirds or more rounds down the screen
                        bmi     ptGoal                                         ; Leave -1, 0 or +1 for the next roll
                        iny                                                    ; Lower the destination one row
                        sbc     #3                                             ; Carry is set, remove three thirds
                        bra     ptDown
ptGoal                  sta     goalThird,x                                    ; Save the signed part of the destination
                        tya                                                    ; Check the whole row against the boundaries
                        cmp     #PLAY_TOP                                      ; Does the goal cross into the HUD?
                        bcc     ptTop                                          ; Clip it at the top of play
                        bne     ptLow                                          ; If farther down, check the bottom instead
                        ldy     goalThird,x                                    ; Exactly at the top, check the fraction too
                        bpl     ptSave                                         ; Zero or positive stays inside the playfield
ptTop                   lda     #PLAY_TOP                                      ; Use the top legal row
                        bra     ptLimit                                        ; Lose any fraction beyond the boundary
ptLow                   cmp     #SCREENH-8                                     ; Last legal top row for an eight-row sprite
                        bcc     ptSave                                         ; Safely above the bottom
                        bne     ptBottom                                       ; Past the limit, bring the whole sprite back
                        ldy     goalThird,x                                    ; Exactly on the limit with a fraction?
                        bmi     ptSave                                         ; A negative fraction points back into play
ptBottom                lda     #SCREENH-8                                     ; Keep the bottom row of the sprite on screen
ptLimit                 stz     goalThird,x                                    ; Discard any excess distance at either edge
ptSave                  sta     landGoal,x                                     ; Seek this rounded height until the next roll
                        rts

; Use the same positive speed going either way. Approach and patrol
; use 3/6 pixel per update. Descending to a walker uses 2/6. Leave
; the zero flag set on arrival, including a call already on target.
seekHeight              sta     zTemp00                                        ; Save the speed in sixths, always positive
                        lda     sprY,x                                         ; Read the current top row
                        cmp     landGoal,x                                     ; Already at the goal?
                        beq     shDone                                         ; Return with the zero flag set
                        lda     landYFrac,x                                    ; Start from the last partial step
                        clc
                        adc     zTemp00                                        ; Add this update's share of a row
                        cmp     #6                                             ; Enough to move a whole row?
                        bcc     shSave                                         ; Wait until we have all six sixths
                        sbc     #6                                             ; Spend one row
                        sta     landYFrac,x                                    ; Save the part left over
                        lda     sprY,x                                         ; Which direction takes us closer?
                        cmp     landGoal,x
                        bcc     shDown                                         ; A smaller row is above the goal
                        dec     sprY,x                                         ; Otherwise climb one row
                        bra     shCheck
shDown                  inc     sprY,x                                         ; Descend one row
shCheck                 lda     sprY,x                                         ; Read the height after the move
                        cmp     landGoal,x                                     ; Leave zero set if we just arrived
shDone                  rts
shSave                  sta     landYFrac,x                                    ; Store the fraction without moving
                        lda     #1                                             ; A nonzero value tells the caller to keep going
                        rts

; Test the vertical search beam against all walking humans. A difference
; of at most four pixels between centres overlaps the 7 and 3 wide boxes.
checkHumans             lda     landWait,x                                     ; Is this lander waiting between attempts?
                        beq     chStart                                        ; Ready to search again
                        dec     landWait,x                                     ; Spend one update of the delay
                        rts
chStart                 ldy     #HUMAN_START                                   ; Start with the first human slot
chNext                  lda     humanState,y                                   ; Only state zero means a free walker
                        bne     chSkip                                         ; Leave reservations, falls and rescues alone
                        jsr     centreDelta                                    ; How far apart are the two centres?
                        clc
                        adc     #4                                             ; Map -4..4 to 0..8
                        cmp     #9                                             ; One unsigned test covers both sides
                        bcc     chRoll                                         ; Try the first walker under us
chSkip                  iny
                        iny                                                    ; Next two-byte human slot
                        cpy     #SPR_END                                       ; Stop beyond the tenth human
                        bcc     chNext
                        rts
; Reserve the walker before the next lander searches.
chRoll                  lda     #36                                            ; Allow a pause after any attempt
                        sta     landWait,x                                     ; Wait 36 updates before searching again
                        jsr     rollByte                                       ; Roll for this particular walker
                        cmp     #154                                           ; 154 of 256 values give about a 60% chance
                        bcs     chDone                                         ; High rolls leave the walker free
                        tya                                                    ; Y is the human's byte offset
                        sta     landTarget,x                                   ; Use it later to follow this exact walker
                        lda     #SELECTED                                      ; Freeze the walk immediately
                        sta     humanState,y                                   ; The next lander will see a reservation
                        inc     landState,x                                    ; PATROL becomes DESCEND
chDone                  rts

; Signed, shortest distance from human centre to lander centre.
centreDelta             lda     sprX,x                                         ; Start with the lander's left edge
                        sec
                        sbc     sprX,y                                         ; Subtract the walker's left edge
                        clc
                        adc     #2                                             ; Centres are three and one pixels in
                        bpl     cdRight                                        ; Nonnegative, check the other side of the world
                        clc
                        adc     #WORLD_W                                       ; Find the positive distance across the seam
cdRight                 cmp     #WORLD_W/2                                     ; Would going the other way be shorter?
                        bcc     cdDone                                         ; Keep the positive distance
                        sbc     #WORLD_W                                       ; Subtract a world to get a negative distance
cdDone                  cmp     #0                                             ; Restore the sign and zero flags for the caller
                        rts

; Align centres at 1/6 px per update and descend at 2/6.
intercept               ldy     landTarget,x                                   ; Look up the reserved human in Y
                        lda     sprY,y                                         ; Get the top of the walker's head
                        sec
                        sbc     #8                                             ; Put the lander's bottom just above the head
                        sta     landGoal,x                                     ; Keep this row as the vertical target
                        lda     #2                                             ; Move two sixths at a time
                        jsr     seekHeight                                     ; Did we reach the pickup height?
                        php                                                    ; Save the answer in the processor flags
                        jsr     centreDelta                                    ; Check horizontal alignment as well
                        beq     icAligned                                      ; Centres match, check the saved height result
                        bmi     icRight                                        ; Negative means the lander is too far left
                        plp                                                    ; Balance the stack before changing course
                        lda     #-1                                            ; One sixth of a pixel left
                        jmp     moveX                                          ; Return through the usual horizontal step
icRight                 plp                                                    ; Discard the saved result on this path too
                        lda     #1                                             ; Move a sixth to the right instead
                        jmp     moveX
icAligned               plp                                                    ; Recover the zero flag left by seekHeight
                        bne     icDone                                         ; Keep descending until both axes agree
                        lda     #CUE_ENEMY+SFX_PICKUP                          ; Request the pickup sound
                        jsr     queueCue
                        lda     #HOIST                                         ; Start hoisting on the next pass
                        sta     landState,x
                        stz     landYFrac,x                                    ; Begin the climb with a fresh two-update clock
icDone                  rts

; A hit before the first pixel of ascent frees a standing walker.
; Once airborne, the human stays directly below the carrier.
liftHuman               ldy     landTarget,x                                   ; Keep Y on the human and X on the carrier
                        lda     sprY,x                                         ; Check the lander's top row
                        cmp     #PLAY_TOP                                      ; Has the carrier reached the ceiling?
                        beq     lhEscape
                        inc     landYFrac,x                                    ; Use this fraction as a two-step clock while lifting
                        lda     landYFrac,x
                        cmp     #2                                             ; One row of lift every two updates
                        bcc     lhDone                                         ; Leave the human standing for the first half step
                        stz     landYFrac,x                                    ; Start counting the next pair
                        dec     sprY,x                                         ; Move the carrier up one row
                        lda     sprY,x                                         ; Get its new height
                        clc
                        adc     #8                                             ; Keep the walker just below its eight rows
                        sta     sprY,y                                         ; Update the passenger in the same pass
                        lda     #LIFTED                                        ; A hit now starts a fall
                        sta     humanState,y                                   ; Mark the human as airborne
lhDone                  rts

; Keep the same slot, count, position and outstanding erase record.
lhEscape                lda     #LOST                                          ; The carrier escaped with this human
                        sta     humanState,y
                        dec     zHumans                                        ; Remove one survivor from the wave bonus
convertLander           inc     zMutants                                       ; The same enemy now counts as a mutant
initMutant              lda     #HUNT                                          ; New arrivals also use this setup
                        sta     landState,x                                    ; Turn a live lander into a hunter
                        lda     #MUTANT_BASE                                   ; First pair of mutant drawing routines
                        sta     mutantFrame,x                                  ; A nonzero frame distinguishes it from a lander
                        stz     landTarget,x                                   ; Release the old human slot
                        stz     landFrac,x                                     ; Discard any lander movement left over
                        stz     landYFrac,x
                        stz     sprTimer,x                                     ; Use the timer for the mutant's age from now on
                        jmp     resetFire                                      ; Pick a firing delay suited to a hunter

; The next play update after losing the last human breaks the planet.
; Arriving landers also convert in place. Dead slots stay dead. Only
; pending landers arrive early, leaving queued mutants on their clock.
losePlanet              entry
                        jsr     playWorld                                      ; Start the independent planet explosion sound
                        inc     zGone                                          ; Future waves will arrive as mutants
                        jsr     breakGround                                    ; Start the flash and set up the flying debris
                        ldx     #0                                             ; Visit even the earliest lander slots
lpLoop                  cpx     zSpawnEnd                                      ; Have we seen all those already in play?
                        bcs     lpPending                                      ; Check the group's waiting list next
                        lda     landState,x                                    ; Is this slot still occupied?
                        beq     lpNext                                         ; Skip a finished explosion
                        cmp     #EXPLODING                                     ; A kill still showing its burst?
                        beq     lpNext
                        lda     mutantFrame,x                                  ; Check the art offset as well as the state
                        bne     lpNext                                         ; Already a mutant, including one still arriving
                        jsr     convertLander                                  ; Convert this lander without allocating a new slot
lpNext                  inx
                        inx                                                    ; Move to the next word
                        bra     lpLoop
lpPending               lda     zPending                                       ; How many enemies have yet to appear?
                        cmp     zQueuedMutants                                 ; The queued mutants are included in that number
                        beq     lpDone                                         ; Only those mutants are left waiting
                        inc     zMutants                                       ; Count one pending lander as a new mutant
                        jsr     spawnMutant                                    ; Give it a slot and reduce the pending count
                        bra     lpPending                                      ; Keep going until no pending landers remain
lpDone                  lda     zPending                                       ; Any scheduled mutants still to come?
                        bne     lpReturn                                       ; Keep their original arrival time
                        stz     zArrival                                       ; No more groups need to be scheduled
lpReturn                rts

; WCMutant alternates the plain view with each of five views. Use
; per-slot age, four refreshes per view and two per random Y roll.
mutantViews             dc      i2'0,0,4,0,8,0,12,0,16,0'                      ; Each entry selects an even/odd sprite pair
flyMutant               lda     sprTimer,x                                     ; Use the age before incrementing it
                        cmp     #40                                            ; Ten table entries of four updates each
                        bcc     fmAge
                        stz     sprTimer,x                                     ; Wrap the clock at the end of the cycle
                        lda     #0                                             ; Also use zero for this update
fmAge                   inc     sprTimer,x                                     ; Keep the next age for the movement roll
                        lsr     a                                              ; Divide by two and discard the low bit
                        and     #$FFFE                                         ; Choose word offsets 0, 2, ... 18
                        tay
                        lda     mutantViews,y                                  ; Pick the pose for this age
                        clc
                        adc     #MUTANT_BASE                                   ; Skip the nine pairs of lander addresses
                        sta     mutantFrame,x                                  ; Keep the pair until the screen alignment is known
; Shortest signed distance between centres. At 3x, Cocoa's two
; unscaled hull widths amount to ten pixels on the IIgs.
                        lda     zShipWorld                                     ; Start at the ship's left edge
                        clc
                        adc     #4                                             ; Align centres at offsets seven and three
                        sec
                        sbc     sprX,x                                         ; Measure from the mutant
                        bpl     fmRight                                        ; Nonnegative, so compare the two routes
                        clc
                        adc     #WORLD_W                                       ; Get the distance going right
fmRight                 cmp     #WORLD_W/2                                     ; Take the shorter of the two routes
                        bcc     fmDelta
                        sbc     #WORLD_W                                       ; Use a negative distance to go left
fmDelta                 pha                                                    ; Keep that direction while we choose the height
                        clc
                        adc     #10                                            ; Map the close range -10..10 to 0..20
                        cmp     #21                                            ; One unsigned compare catches either side
                        bcs     fmFar                                          ; Farther away, weave towards the ship
                        lda     zShipY                                         ; Take the top of the hull
                        sec
                        sbc     #2                                             ; Line up the bottoms of the 8 and 6 row sprites
                        cmp     #PLAY_TOP                                      ; Would the mutant touch the HUD?
                        bcs     fmGoal
                        lda     #PLAY_TOP                                      ; Keep it in the playfield
fmGoal                  sta     landGoal,x                                     ; Aim directly at this height
                        lda     #5                                             ; Use five sixths of a pixel for a close attack
                        jsr     seekHeight
                        bra     fmX                                            ; Now move sideways as well
fmFar                   jsr     wanderY                                        ; Combine random motion with a pull towards the ship
fmX                     pla                                                    ; Get the signed distance back from the stack
                        beq     fmStop                                         ; Already lined up horizontally
                        bmi     fmLeft                                         ; Negative distance means chase to the left
                        lda     #5                                             ; Five sixths of a pixel to the right
                        jmp     moveX                                          ; Use the lander's fractional movement routine
fmLeft                  lda     #-5                                            ; Same speed in the opposite direction
                        jmp     moveX
fmStop                  stz     landFrac,x                                     ; Discard the old fraction when the centres match
                        rts

; Distant mutants drift toward the ship at 1/6 plus a random
; -5/6, 0 or +5/6. Wrap vertically within whole sprite bounds.
wanderY                 lda     sprTimer,x                                     ; Use the new age saved at fmAge
                        lsr     a                                              ; Put the low bit in carry
                        bcc     wyDrift                                        ; Even age, reuse the previous roll
                        jsr     rollByte                                       ; Draw a new vertical speed on odd ages
                        ldy     #-5                                            ; Try five sixths up
                        cmp     #85                                            ; About a third of the rolls go up
                        bcc     wyRoll
                        ldy     #0                                             ; Middle third adds no random motion
                        cmp     #171
                        bcc     wyRoll
                        ldy     #5                                             ; Last third goes down
wyRoll                  tya                                                    ; Copy the chosen speed to A
                        sta     landDX,x                                       ; Reuse this word while moveX takes its step in A
wyDrift                 lda     sprY,x                                         ; Find the vertical alignment of the two hulls
                        clc
                        adc     #2                                             ; Allow for the extra two rows of the mutant
                        cmp     zShipY                                         ; Set carry if level with or below the ship
                        lda     landDX,x                                       ; LDA leaves that carry alone
                        bcs     wyUp                                           ; Bias a level or low mutant upwards
                        inc     a                                              ; Otherwise bias it down one sixth
                        bra     wyStep
wyUp                    dec     a                                              ; Subtract a sixth from the random motion
wyStep                  clc
                        adc     landYFrac,x                                    ; Add any fraction saved last time
                        bmi     wyNegative                                     ; Borrow a pixel to move up
                        cmp     #6                                             ; Have we accumulated an entire row?
                        bcc     wySave                                         ; Keep any smaller amount
                        sbc     #6                                             ; Take the whole row out of the fraction
                        sta     landYFrac,x
                        inc     sprY,x                                         ; Move one row down
                        lda     sprY,x                                         ; Will the bottom of the sprite fit?
                        cmp     #SCREENH-7                                     ; 193 would put its last pixel on row 200
                        bcc     wyDone                                         ; Still on screen
                        lda     #PLAY_TOP                                      ; Reappear at the top of the playfield
                        bra     wyWrap
wyNegative              clc
                        adc     #6                                             ; Add six sixths to cover the borrow
                        sta     landYFrac,x
                        dec     sprY,x                                         ; Pay for it by moving up a row
                        lda     sprY,x
                        cmp     #PLAY_TOP                                      ; Above the first playable row?
                        bcs     wyDone                                         ; Leave a fully visible mutant where it is
                        lda     #SCREENH-8                                     ; Wrap to the lowest legal top row
wyWrap                  sta     sprY,x                                         ; Keep the sprite entirely inside the playfield
wyDone                  rts
wySave                  sta     landYFrac,x                                    ; A fraction alone can wait for another update
                        rts

; X identifies the lander being destroyed. Its target, if any, is
; another byte offset. Use Y for the human so X still names the enemy.
releaseHuman            ldy     landTarget,x                                   ; Which human belongs to this lander?
                        beq     rhDone                                         ; Zero means no reservation
                        stz     landTarget,x                                   ; Break the link before changing the human
                        lda     humanState,y                                   ; Was the walker actually taken off the ground?
                        cmp     #LIFTED
                        bne     rhFree                                         ; No lift yet, let the walker carry on
                        lda     #0                                             ; Start both clocks at zero
                        sta     fallTicks,y                                    ; Count updates for the survival test
                        sta     fallPhase,y                                    ; Count thirds of a pixel for the fall
                        lda     #FALLING                                       ; Let moveHumans take over from the carrier
                        bra     rhSave
rhFree                  lda     #WALKING                                       ; Resume the interrupted walk
rhSave                  sta     humanState,y                                   ; Update just the human slot
rhDone                  rts

; Humans enter the Cocoa AI list first. Keep them first on edge ties.
; Rank the first collision edge along the beam, including clipped boxes.
; The beam covers [zTemp00,zTemp01).
hitTarget               entry
                        lda     shotY,x                                        ; X starts out as the laser slot
                        sta     zTemp02                                        ; Keep its row while X walks the actor tables
                        lda     #-1                                            ; A negative slot means no target yet
                        sta     zTemp03                                        ; A hit will replace it with an even byte offset
; Right edge must be above beam left and below beam right + width.
                        lda     zTemp01                                        ; First column after the beam
                        clc
                        adc     #HUMAN_W                                       ; Add the width of a walker
                        sta     zTemp05                                        ; Right edge limit for a three-pixel target
                        adc     #7-HUMAN_W                                     ; Extend the same limit to seven pixels
                        sta     zTemp06                                        ; Share it with landers, bombers and pods
                        ldx     #HUMAN_START                                   ; Look at humans before any enemy type
htLoop                  lda     zTemp02                                        ; Take the laser row
                        sec
                        sbc     sprY,x                                         ; Measure from the top of this actor
                        cmp     #8                                             ; Both kinds occupy eight rows
                        bcs     htNext                                         ; Reject negative offsets as well as 8 or more
                        cpx     #HUMAN_START                                   ; Which pass through this loop are we on?
                        bcs     htHuman                                        ; Check the human state on the first pass
                        lda     landState,x                                    ; Otherwise test the lander or mutant
                        cmp     #APPROACH                                      ; An arrival is still harmless
                        bcc     htNext                                         ; Skip empty slots too
                        cmp     #EXPLODING                                     ; Do not shoot a burst again
                        beq     htNext
                        lda     sprView,x                                      ; Use the original left edge, even if clipped
                        clc
                        adc     #7                                             ; Get the first column past the seven-pixel box
                        cmp     zTemp06                                        ; Compare with the beam end plus seven
                        bcs     htNext                                         ; The target starts too far to the right
                        cmp     zTemp00                                        ; Can it reach the first column of the beam?
                        bcc     htNext
                        beq     htNext                                         ; Touching the boundary alone is a miss
                        ldy     #11-7                                          ; Make up the width difference from a baiter
                        bra     htCompare
htHuman                 lda     humanState,x                                   ; Consider walkers, passengers and falling humans
                        cmp     #LOST                                          ; Only a lost human is immune
                        beq     htNext
                        lda     sprView,x                                      ; Start from the person's left edge
                        clc
                        adc     #HUMAN_W                                       ; Move past the third pixel
                        cmp     zTemp05                                        ; Use the narrower right edge limit
                        bcs     htNext                                         ; The beam stops before it reaches the walker
                        cmp     zTemp00                                        ; The other end must be strictly inside range
                        bcc     htNext
                        beq     htNext                                         ; Reject a tie at the start boundary
                        ldy     #11-HUMAN_W                                    ; Adjust the three-pixel box for ranking
htCompare               jsr     rankTarget                                     ; Keep the first edge along the beam
htNext                  inx
                        inx                                                    ; Next actor in this part of the list
                        cpx     #HUMAN_START                                   ; Have we visited all 15 lander slots?
                        beq     htPick                                         ; End of the second pass, choose the winner
                        cpx     #SPR_END                                       ; More humans or landers left?
                        bcc     htLoop                                         ; Repeat within the current block
                        jsr     beamBombers                                    ; After humans, let each enemy type compete
                        jsr     beamSwarm                                      ; Check both the pods and their children
                        jsr     beamBaiters                                    ; Check the widest enemy last in this group
                        ldx     #0                                             ; Restart at slot zero for landers and mutants
                        jmp     htLoop                                         ; Too far back for a short branch
htPick                  ldx     zTemp03                                        ; Recover the nearest target's byte offset
                        bmi     htMiss                                         ; Still negative, so this beam can keep going
                        jsr     hitSound                                       ; Pick a sound before changing the target state
                        cpx     #BOMBER_START                                  ; Is it a lander, mutant or human?
                        bcc     htRegular
                        cpx     #POD_START                                     ; Does the slot precede the pods?
                        bcc     htBomber
                        cpx     #BAITER_START                                  ; Pods and swarmers share a kill routine
                        bcc     htSwarm
                        jsr     destroyBaiter                                  ; Otherwise it belongs to a baiter
                        bra     htBurst
htSwarm                 jsr     destroySwarm                                   ; A pod's release will wait for the next AI pass
                        bra     htBurst
htBomber                jsr     destroyBomber                                  ; Score a bomber and restore its first pose
                        bra     htBurst
htRegular               cpx     #HUMAN_START                                   ; Separate the walkers from the landers
                        bcs     htKill                                         ; A human needs its own loss and burst handling
                        jsr     destroyEnemy                                   ; Free any passenger before killing the lander
htBurst                 jsr     scatterBurst                                   ; Choose a drift for the enemy fragments
                        bra     htConsume
htKill                  jsr     shootHuman                                     ; A human costs a survivor and gives no points
htConsume               ldx     zShotSlot                                      ; Recover the laser slot that started the scan
                        stz     shotAge,x                                      ; Remove this beam before testing the next one
                        dec     zActiveShots                                   ; One fewer active laser
                        sec                                                    ; Tell the caller the shot was consumed
                        rts
htMiss                  ldx     zShotSlot                                      ; Restore X even when nothing was hit
                        clc                                                    ; Carry clear lets the laser continue
                        rts

; Say a seven-pixel lander starts at X -2. Its first column past the
; right edge is 5. Add 11 - 7 and we get 9, the same as -2 + 11.
; A three-pixel human starting at -2 also scores 9. We can now compare
; their left edges without losing a tie or treating -2 as 65534.
;
; A = exclusive right edge, Y = 11 minus box width. Going right,
; compare left edges biased by 11 for unsigned comparisons at X < 0.
; Going left, all overlapping right edges are positive. Keep first tie.
rankTarget              entry
                        bit     zShotDX                                        ; Copy the direction's sign into the negative flag
                        bmi     htRank                                         ; Moving left, compare right edges directly
                        sty     zShotInk                                       ; Borrow the ink word until we know it is a miss
                        clc
                        adc     zShotInk                                       ; Add 11 minus width to get left edge plus 11
htRank                  ldy     zTemp03                                        ; Have we kept a candidate yet?
                        bmi     htBest                                         ; The first overlap wins by default
                        ldy     zShotDX                                        ; Which direction are we firing?
                        bmi     htReverse                                      ; A leftward beam wants the larger right edge
                        cmp     zTemp04                                        ; Going right, compare the adjusted left edges
                        bcs     htReturn                                       ; Keep the previous hit on a tie or a larger X
                        bra     htBest                                         ; A smaller X is closer to the firing end
htReverse               cmp     zTemp04                                        ; Compare right edges for a leftward beam
                        bcc     htReturn                                       ; A smaller edge is farther along the beam
                        beq     htReturn                                       ; Equal edges preserve the original order
htBest                  sta     zTemp04                                        ; Keep the winning edge for later comparisons
                        stx     zTemp03                                        ; Remember which actor owns that edge
htReturn                rts

; One private random velocity for the whole cloud. Each component
; selects a ten-tick row of offsets from -5 through +5 Cocoa pixels.
burstSeed               dc      i2'$D357'                                      ; Private seed for the drifting fragments
burstRows               dc      i2'0,20,40,60,80,100,120,140,160,180,200'      ; Eleven rows of ten two-byte offsets
scatterBurst            entry
                        jsr     burstRoll                                      ; Pick one row for horizontal drift
                        sta     burstDX,x
                        jsr     burstRoll                                      ; Pick another independently for vertical drift
                        sta     burstDY,x
                        rts
burstRoll               lda     burstSeed                                      ; Start from the last burst roll
                        xba                                                    ; Move the low byte to the high end
                        and     #$FF00                                         ; Keep the seed multiplied by 256
                        clc
                        adc     burstSeed                                      ; Add the original for 257 times the seed
                        asl     a
                        asl     a                                              ; Two shifts multiply that by four
                        clc
                        adc     burstSeed                                      ; Add one more copy for a factor of 1029
                        inc     a                                              ; Advance even a zero seed
                        sta     burstSeed
                        xba                                                    ; Use bits from the high byte
                        and     #30                                            ; Take a word offset between 0 and 30
                        cmp     #22                                            ; There are only eleven entries
                        bcs     burstRoll                                      ; Reroll anything past entry ten
                        tay
                        lda     burstRows,y                                    ; Return a byte offset into the drift table
                        rts

; Mark lost before testing another beam. A surviving abductor needs
; a new course, never a fall or a second loss at the ceiling.
shootHuman              lda     #LOST                                          ; Make the victim unavailable right away
                        sta     humanState,x
                        dec     zHumans                                        ; Reduce the number left for the tally
                        lda     #HUMAN_BURST                                   ; Give the human a shorter burst than an enemy
                        sta     sprTimer,x
                        txa                                                    ; Keep the human's slot number in A
                        ldx     #HUMAN_START-2                                 ; Start at the last possible abductor
shOwner                 cmp     landTarget,x                                   ; Does this lander have the human reserved?
                        beq     shDetach                                       ; Free it whether descending or hoisting
                        dex
                        dex                                                    ; Try the preceding lander
                        bpl     shOwner                                        ; Include the first slot
                        rts                                                    ; No abductor to deal with
shDetach                stz     landTarget,x                                   ; Cancel its claim on the lost human
                        stz     landWait,x                                     ; Allow another search on its next patrol
                        jsr     chooseCourse                                   ; Give the lander a fresh height and direction
                        jmp     resetFire                                      ; Reset its shooting delay too

; Ramming awards the same kill as a laser and releases any passenger.
destroyEnemy            entry
                        jsr     releaseHuman                                   ; A walker may be freed or start to fall
                        lda     mutantFrame,x                                  ; Was the victim a mutant?
                        beq     deBurst                                        ; Zero art offset marks an ordinary lander
                        dec     zMutants                                       ; Remove it from the mutant subset as well
deBurst                 inc     zBaitReset                                     ; This kill delays the next baiter
                        lda     #EXPLODING                                     ; Stop contact and firing immediately
                        sta     landState,x
                        lda     #BURST_TICKS                                   ; Reserve time for all the fragments
                        sta     sprTimer,x
                        dec     zAlive                                         ; One fewer active lander or mutant
                        lda     #150                                           ; Both are worth the same 150 points
                        jmp     addScore                                       ; Return through the shared scoring routine
                        END
