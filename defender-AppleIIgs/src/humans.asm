                        copy    src/globals.asm

HUMANS                  START
                        using   VARIABLES

; Run before the landers. Reserved walkers stand still and the carrier
; updates lifted humans. Laser releases start falling on the next tick.
moveHumans              entry
                        inc     zWalkClock                                     ; Advance the shared walking clock
                        lda     zWalkClock
                        cmp     #20                                            ; One step every 20 updates
                        bcc     mhStart
                        stz     zWalkClock                                     ; Zero means take a step this time
mhStart                 ldx     #HUMAN_START                                   ; Skip the 15 lander slots
mhNext                  lda     sprTimer,x                                     ; Is a burst still playing here?
                        beq     mhLive                                         ; No burst, check what the human is doing
                        dec     sprTimer,x                                     ; One less update of the explosion
                        bra     mhSkip                                         ; Leave movement alone during the burst
mhLive                  lda     humanState,x                                   ; Use the same byte offset in each table
                        beq     mhWalk                                         ; Walking is state zero
                        cmp     #FALLING                                       ; Has the lander let go?
                        beq     mhFall
                        cmp     #CARRIED                                       ; Or did the player catch this one?
                        bne     mhSkip                                         ; Skip lost humans and those owned by landers
                        jsr     carryHuman                                     ; Ride with the ship and test for a landing
                        bra     mhSkip
mhFall                  jsr     fallHuman                                      ; A fall advances even between walking steps
                        bra     mhSkip

mhWalk                  lda     zWalkClock                                     ; Check the clock for each free walker
                        bne     mhSkip                                         ; Wait for the next step
                        jsr     walkHuman                                      ; Move and change the walking pose
mhSkip                  inx
                        inx                                                    ; Two bytes per human in each array
                        cpx     #SPR_END                                       ; The first bomber follows the last human
                        bcc     mhNext                                         ; Visit all ten slots
                        rts

; Give each walker its own facing. The private sequence keeps abduction
; and fire rolls independent of changes to the walker destinations.
walkRoll                lda     zWalkSeed                                      ; Begin with the previous 16-bit roll
                        xba                                                    ; Exchange the high and low bytes
                        and     #$FF00                                         ; Keep the low byte shifted up by eight bits
                        clc
                        adc     zWalkSeed                                      ; Add the seed to get 257 times the seed
                        asl     a                                              ; Two shifts multiply by four
                        asl     a
                        clc
                        adc     zWalkSeed                                      ; One more seed makes 1029 times the original
                        inc     a                                              ; Add one so even a zero seed can move on
                        sta     zWalkSeed                                      ; Keep the low 16 bits for the next roll
                        rts

; Place the walker at the X chosen by combat.asm. X itself is the
; slot offset. Y lets us look up terrain without losing our place.
startWalker             entry
                        jsr     walkRoll                                       ; Pick a direction for this walker
                        bmi     whLeft                                         ; Use the sign bit as a coin toss
                        stz     walkFrame,x                                    ; First right-facing pose
                        lda     #1                                             ; Walk one pixel to the right per step
                        bra     whStart
whLeft                  lda     #8                                             ; Step over both pairs of right-facing sprites
                        sta     walkFrame,x                                    ; First left-facing pose
                        lda     #-1                                            ; Walk one pixel to the left
whStart                 sta     walkDX,x                                       ; Remember the direction between steps
; In WCAIs the initial centre is 16 display pixels below the ridge.
                        ldy     sprX,x                                         ; Start with the left edge of the human
                        lda     groundY+1,y                                    ; Sample below the middle pixel
                        and     #255                                           ; A word read picked up two adjacent heights
                        inc     a                                              ; Place the top one row below the ridge
                        sta     sprY,x                                         ; Use the same Y for drawing and collisions
whReset                 stz     walkSteps,x                                    ; Pick a new goal on the next walking step
                        stz     walkThird,x                                    ; No partial vertical step to carry over
                        rts

; Choose a depth below the next waypoint's horizon. The whole sprite
; must fit at the bottom and its centre must stay below the ridge.
whGoal                  lda     #WALK_STRIDE                                   ; Look 20 pixels along the route
                        ldy     walkDX,x                                       ; Which way are we going?
                        bpl     whAhead                                        ; Positive means look right
                        lda     #-WALK_STRIDE                                  ; Look left instead
whAhead                 jsr     whWrap                                         ; Add the signed distance and wrap at the seam
                        tay                                                    ; Use that future X to choose a height
                        lda     groundY+1,y                                    ; Take the ridge at the walker's centre
                        and     #255                                           ; Keep just the first byte of the word
                        dec     a                                              ; Allow the head one row above the ridge
                        sta     walkGoal,x                                     ; Highest possible goal for the top of the sprite
                        lda     #SCREENH-HUMAN_H+1                             ; One past the lowest top row that fits
                        sec
                        sbc     walkGoal,x                                     ; Count all the choices, including both ends
                        sta     zTemp00                                        ; Keep this limit through any retries
whRoll                  jsr     walkRoll                                       ; Draw a possible offset below the highest goal
                        xba                                                    ; Bring the high byte into reach
                        and     #127                                           ; Take seven bits, giving 0..127
                        cmp     zTemp00                                        ; Does this offset fit above the screen bottom?
                        bcs     whRoll                                         ; Discard offsets that would put feet off screen
                        adc     walkGoal,x                                     ; Carry is clear, so add the chosen offset
                        sta     walkGoal,x                                     ; Aim for this height over the next stretch
                        lda     #WALK_STRIDE                                   ; Give the walker 20 steps
                        sta     walkSteps,x                                    ; Count down to the next decision
                        rts

; Add the distance in A to this walker's X. Return the wrapped result
; without moving the walker. Both the preview and the step use this.
whWrap                  clc
                        adc     sprX,x                                         ; Add a signed stride or a single step
                        bpl     whHigh                                         ; Skip the left edge correction if positive or zero
                        clc
                        adc     #WORLD_W                                       ; Continue left from the far side
whHigh                  cmp     #WORLD_W                                       ; Did the step take us past the right edge?
                        bcc     whDone                                         ; Still in range
                        sbc     #WORLD_W                                       ; Carry is set, so take off exactly one world
whDone                  rts

; WCHuman takes one atlas pixel horizontally and one Cocoa display
; pixel vertically every ten ticks. Carry thirds between steps.
walkHuman               lda     walkSteps,x                                    ; Are we still on the way to the last goal?
                        bne     whMove                                         ; Use it until all the steps are taken
                        jsr     whGoal                                         ; Plan another stretch
whMove                  dec     walkSteps,x                                    ; Count the step we are about to take
                        lda     walkFrame,x                                    ; Each direction has two poses
                        eor     #4                                             ; Toggle the pose, keeping the direction bit
                        sta     walkFrame,x                                    ; Save the new sprite table offset
                        lda     walkDX,x                                       ; Move one pixel in our chosen direction
                        jsr     whWrap                                         ; Handle a step across the world seam
                        sta     sprX,x                                         ; Commit the new position
                        lda     sprY,x                                         ; Now compare the current height
                        cmp     walkGoal,x                                     ; with the destination at the end of this stretch
                        beq     whClamp                                        ; Already there, just check the local terrain
                        bcc     whDown                                         ; A smaller row puts us above the goal
                        dec     walkThird,x                                    ; Accumulate a third of a pixel upwards
                        lda     walkThird,x
                        cmp     #-3                                            ; Enough for a full pixel?
                        bne     whClamp                                        ; Keep accumulating if short
                        dec     sprY,x                                         ; Climb one row
                        bra     whWhole                                        ; We spent the whole pixel
whDown                  inc     walkThird,x                                    ; Accumulate a third downwards instead
                        lda     walkThird,x
                        cmp     #3                                             ; Wait for all three thirds
                        bne     whClamp
                        inc     sprY,x                                         ; Move down one row
whWhole                 stz     walkThird,x                                    ; Begin the next pixel from zero
whClamp                 ldy     sprX,x                                         ; Look under the walker at the new X
                        lda     groundY+1,y                                    ; Read the height under the middle of the sprite
                        and     #255
                        sec
                        sbc     #HUMAN_H/2                                     ; Subtract four to measure from the head
                        cmp     sprY,x                                         ; Would the centre stick up above the ridge?
                        bcc     whDone                                         ; Already below it
                        beq     whDone                                         ; Exactly on the line is also fine
                        sta     sprY,x                                         ; Follow the ridge down immediately
                        stz     walkThird,x                                    ; Drop the fraction left from the old height
                        rts

; Ground at the middle of the three-pixel sprite. The terrain table
; includes the seam copy, so X=2559 samples world column zero.
standingY               ldy     sprX,x                                         ; Get the left edge of this human
                        lda     groundY+1,y                                    ; The middle pixel is one farther right
                        and     #$FF                                           ; Discard the next terrain column
                        sec
                        sbc     #HUMAN_H                                       ; Return the top Y with feet just above the ridge
                        rts

; WCHuman falls two Cocoa pixels per tick. At 1x and 60 Hz that's
; one whole pixel every three updates. Keep elapsed time separately
; from world Y so the survival test uses the original 50-tick limit.
fallHuman               inc     fallTicks,x                                    ; Every update counts toward a fatal fall
                        inc     fallPhase,x                                    ; Advance the separate movement clock
                        lda     fallPhase,x
                        cmp     #3                                             ; Three updates make one pixel
                        bcc     fhCatch                                        ; The ship can catch us between steps too
                        stz     fallPhase,x                                    ; Start another group of three
                        inc     sprY,x                                         ; One row closer to the ground

; Test the actual hull, excluding exhaust. Wrap the horizontal
; difference before testing the two half-open sprite rectangles.
fhCatch                 lda     zDeath                                         ; Is the ship exploding?
                        bne     fhGround                                       ; No rescues until the next life
                        lda     sprY,x                                         ; Start with the top of the falling human
                        sec
                        sbc     zShipY                                         ; Measure down from the top of the hull
                        clc
                        adc     #HUMAN_H-1                                     ; Shift the possible overlaps -7..5 to 0..12
                        cmp     #SHIP_H+HUMAN_H-1                              ; Use an unsigned compare to test both limits
                        bcs     fhGround                                       ; No shared row, check for a landing
                        lda     sprX,x                                         ; Do the same test across the screen
                        sec
                        sbc     zShipWorld                                     ; Use world X so camera motion cancels out
                        clc
                        adc     #HUMAN_W-1                                     ; A three-pixel human may start two pixels left
                        bpl     fhRight                                        ; Check the right seam if the result is positive
                        clc
                        adc     #WORLD_W                                       ; Bring negative distances around the seam
fhRight                 cmp     #WORLD_W                                       ; The two-pixel allowance can cross the seam too
                        bcc     fhCheck
                        sbc     #WORLD_W                                       ; Back to the start of the world
fhCheck                 cmp     #SHIP_W+HUMAN_W-1                              ; Offsets 0..16 mean at least one shared column
                        bcs     fhGround                                       ; Missed the hull
                        lda     #CARRIED                                       ; Caught before testing the ground
                        sta     humanState,x                                   ; The ship controls the position from here on
                        stz     fallTicks,x                                    ; Forget how long the fall lasted
                        lda     #CUE_CATCH+SFX_CATCH                           ; Request the catch sound
                        jsr     queueCue
                        jsr     awardRescue                                    ; Give 500 at the point of contact
                        bra     carryHuman                                     ; Attach now, even if we can land immediately

; Catch wins on the contact tick. Only a short unaided fall scores.
fhGround                jsr     standingY                                      ; Find the top Y of a standing human here
                        cmp     sprY,x                                         ; Have the feet reached the ridge?
                        beq     fhLand                                         ; Exactly on the ground
                        bcs     fhDone                                         ; Ground is still below us
fhLand                  jsr     whReset                                        ; Forget the route from before the fall
                        lda     fallTicks,x                                    ; How long did we fall?
                        cmp     #FATAL_TICKS                                   ; 100 updates is already too long
                        bcs     fhLost                                         ; A long fall costs a survivor
                        stz     humanState,x                                   ; Short fall, back to walking
                        stz     fallTicks,x                                    ; Ready for a future abduction
                        lda     #CUE_HUMAN+SFX_WESSELS                         ; Play the safe landing sound
                        jsr     queueCue
                        lda     #250                                           ; Award half the value of a catch
                        jmp     showAward                                      ; Add the points and show the number
fhDone                  rts
fhLost                  lda     smartActive                                    ; Is a smart bomb going off on this update?
                        bne     fhSilent                                       ; Let the bomb's sound take precedence
                        lda     #CUE_HUMAN+SFX_LANDERDIE                       ; Otherwise request the loss sound
                        jsr     queueCue
fhSilent                lda     #LOST                                          ; No walker returns from this fall
                        sta     humanState,x                                   ; Retire this slot
                        dec     zHumans                                        ; One fewer survivor for the wave bonus
                        rts

; Centre cargo under the hull in world space, independent of facing.
; Landing tests the new column even on a horizontal pass into a slope.
carryHuman              lda     zShipWorld                                     ; Begin at the left of the hull
                        clc
                        adc     #6                                             ; Centre three pixels under fifteen
                        cmp     #WORLD_W                                       ; Did the passenger cross the seam?
                        bcc     caPlace
                        sbc     #WORLD_W                                       ; Wrap even if the hull's origin has not
caPlace                 sta     sprX,x                                         ; Save the passenger's world X
                        lda     zShipY                                         ; Measure down from the top of the hull
                        clc
                        adc     #SHIP_H                                        ; Place the head just below the sixth row
                        sta     sprY,x                                         ; Move vertically with the ship
                        jsr     standingY                                      ; Look up the ground at the new X
                        cmp     sprY,x                                         ; Have the feet touched down?
                        beq     caLand                                         ; Exactly on the ridge
                        bcs     caDone                                         ; Keep carrying while there is room underneath
caLand                  sta     sprY,x                                         ; Bring the feet back up to the surface
                        jsr     whReset                                        ; Plan a new walk from the landing point
                        stz     humanState,x                                   ; Free to walk and be picked up again
                        lda     #CUE_RETURN+SFX_WESSELS                        ; Request the delivery sound
                        jsr     queueCue
awardRescue             lda     #500                                           ; Both the catch and the return earn 500
                        jmp     showAward                                      ; Score and display the award at the human
caDone                  rts
                        END
