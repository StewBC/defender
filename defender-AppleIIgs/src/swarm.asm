                        copy    src/globals.asm

SWARM                   START
                        using   VARIABLES

; Outstanding counts survive death. Within a life append eight slots
; per pod, never recycling a burst. Leave all erase records intact.
resetPods               entry
                        lda     zPods                                          ; Any unopened pods left?
                        ora     zSwarmers                                      ; Or swarmers returning from the last life?
                        beq     rpTime                                         ; With neither, leave the arrival clock at zero
                        lda     #120                                           ; Both groups arrive two seconds after placement
rpTime                  sta     zPodDue                                        ; Count flight updates to their return
                        ldx     #POD_START                                     ; Start at the first pod slot
                        stx     zSwarmEnd                                      ; Until then there are no slots to visit
rpClear                 stz     landState,x                                    ; Forget the old movement or burst state
                        stz     sprTimer,x                                     ; Cancel any unfinished animation
                        inx
                        inx                                                    ; Each entry uses two bytes
                        cpx     #BAITER_START                                  ; Stop just before the baiter slots
                        bcc     rpClear                                        ; Clear all five pods and forty possible children
                        rts

podRoll                 lda     zPodSeed                                       ; Keep pod and swarm rolls on their own sequence
                        asl     a
                        asl     a                                              ; Two shifts multiply the seed by four
                        clc
                        adc     zPodSeed                                       ; Add the original once more
                        inc     a                                              ; Five times the seed plus one
                        sta     zPodSeed                                       ; Keep the 16-bit result
                        xba                                                    ; Exchange bytes to get at the high eight bits
                        and     #255                                           ; Return just those bits in A
                        rts

; Signed 8.8 pixels per refresh. Pod motion in Cocoa tenths / 6.
; In these tables 256 means one pixel per update. A value of -64
; moves a quarter pixel up or left. Keep the fractions between moves.
podSpeed                dc      i2'-64,-60,-55,-51,-47,-43,-38,-34,-30,-26,-21,-17,-13,-9,-4'
                        dc      i2'0,4,9,13,17,21,26,30,34,38,43,47,51,55,60'
scatterSpeed            dc      i2'-427,-384,-341,-299,-256,-213,-171,-128,-85,-43'
                        dc      i2'0,43,85,128,171,213,256,299,341,384'

rollPod                 jsr     podRoll                                        ; Choose a gentle drift for one axis
                        and     #31                                            ; Five bits give 32 possible choices
                        cmp     #30                                            ; The table holds thirty speeds
                        bcs     rollPod                                        ; Try again for the last two values
                        asl     a                                              ; Double the index for a table of words
                        tay
                        lda     podSpeed,y                                     ; Return the signed drift in A
                        rts
rollScatter             jsr     podRoll                                        ; Give a newly released swarmer more speed
                        and     #31
                        cmp     #20                                            ; Twenty choices for each axis
                        bcs     rollScatter                                    ; Reroll values 20..31
                        asl     a                                              ; Two bytes per speed
                        tay
                        lda     scatterSpeed,y                                 ; Return one component of the launch velocity
                        rts

; Keep the entry spread clear of the view, at twice the sprite
; height below the top. Positions are always the art's top left.
arrive                  jsr     podRoll                                        ; Choose a starting point in the unseen world
                        asl     a                                              ; Space possible starts eight pixels apart
                        asl     a
                        asl     a
                        clc
                        adc     #SCREENW+24                                    ; Leave a gap beyond the right edge
                        adc     zCamX                                          ; Convert camera distance to world X
                        jsr     wrapX                                          ; Store it on the correct side of the seam
                        jsr     entrySound                                     ; Only a visible arrival would make a sound
                        lda     #128                                           ; Half a pixel for rounding
                        sta     driftFracX,x                                   ; Start both axes halfway through a pixel
                        sta     driftFracY,x
                        lda     #ARRIVING                                      ; The pieces have to come together before flight
                        sta     landState,x
                        lda     #44                                            ; 22 poses at two updates each
                        sta     sprTimer,x
                        rts

; All pods use one animation clock. A returning swarmer gets its own
; slot beyond the five reserved for pods, even if only one pod remains.
spawnPods               lda     #POD_BASE                                      ; First pair of pod drawing routines
                        sta     zPodArt
                        lda     #6                                             ; Hold each pose for six updates
                        sta     zPodClock
                        ldx     #POD_START                                     ; Start filling the pod slots
                        lda     zPods                                          ; How many still need to appear?
                        beq     spSurvivors                                    ; We may have only swarmers left
                        sta     zTemp00                                        ; Count off the pods without changing the roster
spPod                   jsr     arrive                                         ; Place the pod off screen and start its timer
                        lda     #PLAY_TOP+11                                   ; Put the top at row 43
                        sta     sprY,x
                        jsr     rollPod                                        ; Pick the horizontal speed
                        beq     spLeft                                         ; Treat zero as leftward too
                        bmi     spLeft                                         ; Negative rolls already point left
                        clc
                        adc     #43                                            ; Give rightward motion an extra 1/6 pixel
                        bra     spSave
spLeft                  sec
                        sbc     #43                                            ; Give leftward motion the same extra push
spSave                  sta     driftX,x                                       ; Every pod now has some sideways motion
                        jsr     rollPod                                        ; Make a separate vertical roll
                        sta     driftY,x                                       ; Allow even a level path
                        inx
                        inx                                                    ; One word per slot
                        dec     zTemp00                                        ; One fewer pod to place
                        bne     spPod                                          ; Give the next one its own position and speeds
spSurvivors             ldx     #SWARM_START                                   ; Jump over any unused pod slots
                        lda     zSwarmers                                      ; How many swarmers survived the previous life?
                        beq     spDone                                         ; No survivors, leave space for the first release
                        sta     zTemp00
spSwarm                 jsr     arrive                                         ; Assemble at a new point outside the view
                        lda     #PLAY_TOP+6                                    ; These shorter sprites start at row 38
                        sta     sprY,x
                        stz     driftX,x                                       ; Returning swarmers begin at rest
                        stz     driftY,x
                        lda     #1                                             ; Ready to shoot on the first visible active tick
                        sta     swarmFire,x                                    ; Use the same firing timer as a new swarmer
                        inx
                        inx                                                    ; Move to the next word
                        dec     zTemp00
                        bne     spSwarm                                        ; Place the rest of the survivors
spDone                  stx     zSwarmEnd                                      ; First free byte for the next batch of eight
                        rts

; Pod death is collected on the next AI pass. The new swarm can
; collide immediately but moves and paints only on the following pass.
openPod                 dec     zPods                                          ; Collect one pending pod kill
                        lda     #1000                                          ; Award the points even if the swarm is suppressed
                        jsr     addScore
                        lda     smartActive                                    ; Did the smart bomb hit on this pass?
                        beq     opRelease                                      ; Ordinary kills always release eight
opRoll                  jsr     podRoll                                        ; One roll decides all eight releases
                        and     #127                                           ; Seven bits give 0..127
                        cmp     #100
                        bcs     opRoll                                         ; Keep only 0..99
                        cmp     #67                                            ; Rolls 0..66 suppress the release
                        bcs     opRelease                                      ; The other 33 rolls let all eight out
                        rts                                                    ; No children this time
opRelease               lda     zSwarmers                                      ; Get the number still outstanding
                        clc
                        adc     #8                                             ; Count all eight for the wave clear test
                        sta     zSwarmers
                        lda     sprX,x                                         ; Start at the pod's left edge
                        inc     a                                              ; Centre five pixels inside seven
                        sta     zTemp00                                        ; Use this X for every child
                        lda     sprY,x                                         ; Start at the pod's top edge
                        inc     a                                              ; Set the children one row farther down
                        sta     zTemp01
                        lda     #8                                             ; Eight independent pairs of launch speeds
                        sta     zTemp02
                        phx                                                    ; Save the parent's slot on the stack
                        ldx     zSwarmEnd                                      ; Append to the list, even if earlier slots are empty
opChild                 lda     zTemp00                                        ; Recover the common starting X
                        jsr     wrapX                                          ; Adding one could have crossed the seam
                        lda     zTemp01
                        sta     sprY,x                                         ; All eight start at the same height
                        lda     #128                                           ; Begin with half a pixel on both axes
                        sta     driftFracX,x
                        sta     driftFracY,x
                        jsr     rollScatter                                    ; Roll the horizontal launch speed
                        sta     driftX,x
                        jsr     rollScatter                                    ; Roll the vertical speed independently
                        sta     driftY,x
                        jsr     swarmCooldown                                  ; Give each child its own time to first fire
                        lda     #NEWBORN                                       ; A newborn can be hit before it moves
                        sta     landState,x
                        lda     #46                                            ; Allow 23 original ticks to spread out
                        sta     sprTimer,x
                        inx
                        inx                                                    ; Advance one slot
                        dec     zTemp02                                        ; How many more to release?
                        bne     opChild
                        stx     zSwarmEnd                                      ; Publish the end of the enlarged list
                        plx                                                    ; Resume processing the parent
                        rts

swarmCooldown           jsr     podRoll                                        ; Choose the next interval between shots
                        and     #127                                           ; Try the low seven bits
                        cmp     #120                                           ; Keep 120 equally likely choices
                        bcs     swarmCooldown
                        adc     #23                                            ; Carry clear, shift the range to 23..142
                        asl     a                                              ; Two flight updates per original tick
                        sta     swarmFire,x                                    ; Wait 46..284 visible updates
                        rts

swarmStep               entry
                        lda     zPodDue                                        ; Is the group still waiting to enter?
                        beq     ssActors                                       ; No, process the existing slots
                        dec     zPodDue                                        ; Count down towards arrival
                        bne     ssDone                                         ; Leave the sky clear a little longer
                        jmp     spawnPods                                      ; Set up the group and return
ssActors                ldx     zSwarmEnd                                      ; Start just past the last swarmer
                        cpx     #POD_START                                     ; An empty list ends where the pods start
                        beq     ssDone
; Walk backwards so a fresh release cannot take a movement step.
                        lda     zPods                                          ; Any pods left to animate?
                        beq     ssLoop                                         ; Only the swarmers need attention
                        dec     zPodClock                                      ; One fewer update of this pose
                        bne     ssLoop                                         ; Keep the current address pair
                        lda     #6                                             ; Give the next pose six updates
                        sta     zPodClock
                        lda     zPodArt                                        ; Which pair are we showing now?
                        clc
                        adc     #4                                             ; Two addresses take four bytes
                        cmp     #SWARM_BASE                                    ; The swarmer follows the third pod pose
                        bcc     ssFrame
                        lda     #POD_BASE                                      ; Back to the first pose
ssFrame                 sta     zPodArt                                        ; One change covers all the pods
ssLoop                  dex
                        dex                                                    ; Back up to the preceding word
                        lda     landState,x                                    ; What is this actor doing?
                        beq     ssNext                                         ; Skip unused slots
                        cmp     #ARRIVING                                      ; Still coming together?
                        beq     ssEntry
                        cmp     #EXPLODING                                     ; Breaking apart instead?
                        beq     ssBurst
                        cmp     #DRIFTING                                      ; A pod follows its steady course
                        beq     ssMove                                         ; No steering needed
                        cmp     #PURSUIT                                       ; Chasing the ship?
                        beq     ssChase
                        cmp     #NEWBORN                                       ; First update after leaving the pod?
                        bne     ssScatter                                      ; An older swarmer is already scattering
                        inc     landState,x                                    ; NEWBORN changes to SCATTER
ssScatter               jsr     scatterStep                                    ; Move and slow down before the chase
                        bra     ssNext
ssChase                 jsr     steer                                          ; Adjust the course every other update
ssMove                  jsr     moveDrifter                                    ; Take the actual step on every update
ssNext                  cpx     #POD_START                                     ; Did we just visit the very first pod?
                        bne     ssLoop
ssDone                  rts
ssEntry                 dec     sprTimer,x                                     ; One update closer to full assembly
                        bne     ssNext                                         ; Hold still until the pieces have met
                        lda     #DRIFTING                                      ; A pod will start drifting
                        cpx     #SWARM_START                                   ; Which block of slots are we in?
                        bcc     ssLive                                         ; Keep the pod state
                        lda     #46                                            ; A returning swarmer spends 46 updates at rest
                        sta     sprTimer,x
                        lda     #SCATTER                                       ; Use the usual scatter countdown
ssLive                  sta     landState,x                                    ; Ready for the next movement pass
                        bra     ssNext
ssBurst                 cpx     #SWARM_START                                   ; Did a pod or one of its children explode?
                        bcs     ssAge                                          ; Only a pod can release more enemies
                        lda     podPending-POD_START,x                         ; Index the small pending table from slot zero
                        beq     ssAge                                          ; Was the release already handled?
                        stz     podPending-POD_START,x                         ; Take the request just once
                        jsr     openPod                                        ; Award points and perhaps append eight children
ssAge                   dec     sprTimer,x                                     ; Advance the burst whether or not a pod opened
                        bne     ssNext
                        stz     landState,x                                    ; Remove the actor after the last pose
                        bra     ssNext

; One signed word holds each step. Its high byte counts whole pixels,
; its low byte counts 256ths. For example, adding $0080 to a leftover
; $00C0 gives $0140. Move one pixel and keep $40 for next time.
moveDrifter             entry
                        lda     driftX,x                                       ; Signed horizontal travel for this update
                        clc
                        adc     driftFracX,x                                   ; Include the fraction left from the last move
                        pha                                                    ; Save the sum before splitting the bytes
                        and     #255                                           ; Keep the fractional part
                        sta     driftFracX,x
                        pla                                                    ; Get the whole sum back
                        jsr     signedStep                                     ; Extend the sign of the high byte into a word
                        clc
                        adc     sprX,x                                         ; Move the top left in world space
                        jsr     wrapX                                          ; Cross the seam without losing the fraction
                        lda     driftY,x                                       ; Repeat for vertical travel
                        clc
                        adc     driftFracY,x                                   ; Add the saved part of a row
                        pha                                                    ; Keep both bytes on the stack
                        and     #255                                           ; Separate the fraction
                        sta     driftFracY,x
                        pla                                                    ; Restore the signed total
                        jsr     signedStep                                     ; Get the whole rows to travel
                        clc
                        adc     sprY,x                                         ; A now holds the new top row
                        cpx     #BAITER_START                                  ; Baiters use this movement routine too
                        bcs     mdSave                                         ; Allow them to come in from above the field
                        cpx     #SWARM_START                                   ; Pods and swarmers have different heights
                        bcc     mdPod
                        cmp     #PLAY_TOP+2                                    ; First legal swarmer row is 34
                        bcc     mdBottom                                       ; Crossing the ceiling sends it to the bottom
                        cmp     #SCREENH-5                                     ; Row 194 is the last legal top
                        bcc     mdSave                                         ; Still between the limits
                        lda     #PLAY_TOP+2                                    ; Crossing the bottom brings it back to row 34
                        bra     mdSave
mdBottom                lda     #SCREENH-6                                     ; Reappear near the bottom of the screen
                        bra     mdSave
mdPod                   cmp     #PLAY_TOP+4                                    ; Row 36 is the highest legal top for a pod
                        bcc     mdLow                                          ; Wrap a climb to the bottom
                        cmp     #SCREENH-10                                    ; Row 189 is the lowest
                        bcc     mdSave
                        lda     #PLAY_TOP+4                                    ; Wrap a dive to the top
                        bra     mdSave
mdLow                   lda     #SCREENH-11                                    ; Return the pod to its lowest position
mdSave                  sta     sprY,x                                         ; Keep the new top row for drawing and contact
                        rts

; One Cocoa tick per pair of updates. Reduce speed by 5/256
; after both half steps, then hand the residual tangent to pursuit.
scatterStep             jsr     moveDrifter                                    ; Move before reducing the speed
                        dec     sprTimer,x                                     ; Spend one of the 46 scatter updates
                        lda     sprTimer,x
                        lsr     a                                              ; Put the low bit of the remaining time in carry
                        bcs     scDone                                         ; Odd count, only half the tick has passed
                        lda     driftX,x                                       ; Reduce the horizontal component
                        jsr     slowScatter
                        sta     driftX,x                                       ; Keep the slower step for both halves
                        lda     driftY,x                                       ; Do the same for vertical motion
                        jsr     slowScatter
                        sta     driftY,x
                        lda     sprTimer,x                                     ; How much scatter time remains?
                        bne     scDone                                         ; Keep spreading until it runs out
                        inc     landState,x                                    ; SCATTER gives way to PURSUIT
                        lda     driftX,x                                       ; Take the last horizontal step
                        jsr     tangent                                        ; Convert it to a slope for steering
                        sta     swarmVX,x                                      ; Keep moving smoothly into the chase
                        lda     driftY,x                                       ; Carry the last vertical step across too
                        jsr     tangent
                        sta     swarmVY,x
scOffset                jsr     podRoll                                        ; Start with some vertical error in the aim
                        and     #127                                           ; Try a number from 0 to 127
                        cmp     #100
                        bcs     scOffset                                       ; Reroll any value over 99
                        sta     swarmAimY,x                                    ; Shrink this distance as the chase goes on
scDone                  rts

; One full tick is two updates. Convert a step in 256ths per update
; to eighths per tick by multiplying by 2 * 8 / 256, or dividing by 16.
tangent                 cmp     #$8000                                         ; Put the sign bit in carry
                        ror     a                                              ; Roll the sign back in as we halve the value
                        cmp     #$8000
                        ror     a                                              ; Now a quarter of the original
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a                                              ; Four signed shifts give the new slope
                        rts
slowScatter             bpl     slPositive                                     ; Slow both directions by the same amount
                        eor     #$FFFF                                         ; For negative motion take the complement
                        inc     a                                              ; and add one to get the magnitude
                        jsr     slPositive                                     ; Use the positive calculation below
                        eor     #$FFFF                                         ; Negate the smaller result
                        inc     a
                        rts                                                    ; Return with the original direction
slPositive              sta     zTemp03                                        ; Keep the original speed
                        asl     a
                        asl     a                                              ; Two shifts give four times the speed
                        clc
                        adc     zTemp03                                        ; Add one more copy to make five
                        adc     #128                                           ; Add half of 256 for rounding
                        xba                                                    ; Move the whole part down
                        and     #255                                           ; Rounded amount to lose this tick
                        sta     zTemp04
                        lda     zTemp03                                        ; Recover the original speed
                        sec
                        sbc     zTemp04                                        ; Subtract about two percent
                        rts

; Aim past the hull centre on the shorter wrapped route. Re-roll
; horizontal overshoot every 31 Cocoa ticks and shrink vertical error.
steer                   lda     sprTimer,x                                     ; Time until the next change of target
                        beq     stTarget                                       ; Zero also starts the very first chase
                        dec     sprTimer,x                                     ; Count down but keep the old value in A
                        lsr     a                                              ; Was the old count even?
                        bcc     stTick                                         ; Even counts begin a new pair of updates
                        rts                                                    ; Odd counts repeat the last step
stTarget                jsr     podRoll                                        ; Choose how far to fly past the ship
                        cmp     #160                                           ; Less than half a screen
                        bcs     stTarget
                        sta     swarmAimX,x                                    ; Keep this overshoot for 62 updates
; Multiply by 29/32, rounding down so the last pixels decay too.
                        lda     swarmAimY,x                                    ; Start with the last vertical error
                        sta     zTemp00                                        ; Keep a copy for the multiply
                        asl     a                                              ; Double it
                        clc
                        adc     zTemp00                                        ; Add another copy to get three times the error
                        adc     #31                                            ; Add 31 so division by 32 rounds up
                        lsr     a                                              ; Five shifts divide by 32
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        sta     zTemp00                                        ; Amount to remove, at least one if still off
                        lda     swarmAimY,x                                    ; Recover the original vertical error
                        sec
                        sbc     zTemp00                                        ; Keep roughly nine tenths for the next chase
                        sta     swarmAimY,x
                        lda     #61                                            ; This update plus 61 more makes 31 full ticks
                        sta     sprTimer,x                                     ; Reuse the timer that used to count the scatter
stTick                  lda     swarmVX,x                                      ; Check the horizontal slope before turning
                        cmp     #$8000                                         ; The high bit means it is negative
                        bcs     stNegative                                     ; Leave leftward slopes uncapped
                        cmp     #1601                                          ; Allow a positive slope up to 1600
                        bcc     stDirection
                        lda     #1600                                          ; Limit it to 200 pixels in units of eighths
                        sta     swarmVX,x
stDirection             cmp     #0                                             ; Is there any horizontal motion?
                        beq     stSlow                                         ; Start gently from rest
                        lda     zFacing                                        ; Moving right, turn harder if the ship faces left
                        bra     stMode
stNegative              lda     zFacing                                        ; Moving left, reverse the test
                        eor     #12                                            ; Toggle the two facing values
                        bra     stMode
stSlow                  lda     #0                                             ; Zero selects the softer response
stMode                  sta     zTemp05                                        ; Use the same response for both axes
                        lda     zShipWorld                                     ; Start at the left edge of the hull
                        clc
                        adc     #5                                             ; Align the centres, 7 pixels in versus 2
                        sec
                        sbc     sprX,x                                         ; Horizontal distance to the ship
                        bpl     stRoute
                        clc
                        adc     #WORLD_W                                       ; Measure rightwards round the seam
stRoute                 cmp     #WORLD_W/2                                     ; Which route is shorter?
                        bcs     stWest                                         ; Choose left on a half-world tie
                        clc
                        adc     swarmAimX,x                                    ; Go past the ship to the right
                        bra     stX
stWest                  sbc     #WORLD_W                                       ; Convert to the shorter negative distance
                        sec
                        sbc     swarmAimX,x                                    ; Aim past the ship to the left
stX                     ldy     swarmVX,x                                      ; Y supplies the old horizontal slope
                        jsr     cubicStep                                      ; Turn towards the target
                        sta     driftX,x                                       ; A holds the step for each half of the tick
                        tya                                                    ; Y holds the new slope
                        sta     swarmVX,x                                      ; Start the next turn with that slope
                        lda     zShipY                                         ; Aim for the height of the hull centre
                        inc     a                                              ; Allow for the different sprite heights
                        sec
                        sbc     sprY,x                                         ; How far down to the ship?
                        bcc     stBelow                                        ; Already below it?
                        beq     stBelow                                        ; Treat a tie the same way
                        sbc     swarmAimY,x                                    ; Above the ship, aim a little higher
                        bra     stY
stBelow                 clc
                        adc     swarmAimY,x                                    ; Below it, aim a little lower
stY                     ldy     swarmVY,x                                      ; Apply the same turn to the vertical motion
                        jsr     cubicStep
                        sta     driftY,x                                       ; Step for both updates
                        tya
                        sta     swarmVY,x                                      ; Remember the vertical slope
stDone                  rts

; The tangent is the slope of the flight path along one axis. Pull
; towards the target and take away a little of the old slope so the
; turn is gradual. The same code works for both X and Y.
;
; A = signed distance, Y = tangent in eighths of a pixel.
; Approximate eval_cubic at t=.01 or .026. Delta tangent is
; .5*d - 5*v/128 or 1.25*d - 13*v/128. Four times the damping
; term gives the half-tick 8.8 displacement. Use the mean tangent.
; Baiters also use .048 (negative mode), 2.1875*d - 3*v/16.
cubicStep               entry
                        sta     zTemp00                                        ; Save the signed distance to the target
                        lda     zTemp05                                        ; How sharply should we turn?
                        bmi     cuBait                                         ; Negative mode is for the fastest baiter turn
                        bne     cuFast                                         ; Positive mode is the middle rate
                        lda     zTemp00                                        ; Zero selects the gentlest response
                        cmp     #$8000                                         ; Copy the sign into carry
                        ror     a                                              ; Keep the sign while dividing distance by two
                        bra     cuForce
cuBait                  lda     zTemp00                                        ; Start the sharpest turn with the full distance
                        asl     a                                              ; Double it
                        clc
                        adc     zTemp00                                        ; Three copies of the distance
                        jsr     tangent                                        ; Four signed shifts give 3/16 of the distance
                        clc
                        adc     zTemp00                                        ; Add the first whole distance
                        clc
                        adc     zTemp00                                        ; And the second for a total of 2 + 3/16
                        bra     cuForce
cuFast                  lda     zTemp00                                        ; Use the middle rate for a firmer turn
                        cmp     #$8000
                        ror     a                                              ; Half the distance
                        cmp     #$8000
                        ror     a                                              ; A quarter of the distance
                        clc
                        adc     zTemp00                                        ; Add the original to get 1 + 1/4
cuForce                 sta     zTemp00                                        ; Keep the pull towards the target
                        tya                                                    ; Convert the incoming slope to a damping term
                        jsr     halfDelta                                      ; Scale it for the chosen turn rate
                        cmp     #$8000
                        ror     a                                              ; Halve it to get the amount to subtract
                        sta     zTemp01                                        ; Save that resistance to the turn
                        lda     zTemp00                                        ; Back to the pull of the target
                        sec
                        sbc     zTemp01                                        ; How much should the slope change?
                        sta     zTemp01                                        ; Keep the change for computing the average
                        tya                                                    ; Start from the previous slope
                        clc
                        adc     zTemp01                                        ; Apply the change
                        tay                                                    ; Return the new slope in Y
                        lda     zTemp01                                        ; Take the change again
                        cmp     #$8000
                        ror     a                                              ; Halve it with the sign intact
                        sta     zTemp01
                        tya                                                    ; Start from the new slope
                        sec
                        sbc     zTemp01                                        ; Back up half the change to get the mean
                        jsr     halfDelta                                      ; Scale that mean for the current turn rate
                        asl     a                                              ; Double the result for the 8.8 movement step
                        rts
; v * 5/64, 13/64 or 3/8. Shift before adding to avoid overflow.
halfDelta               bpl     hdPositive                                     ; Use the magnitude for the shifts below
                        eor     #$FFFF                                         ; Take the complement of a negative slope
                        inc     a
                        jsr     hdPositive                                     ; Scale the positive magnitude
                        eor     #$FFFF                                         ; Restore the direction with a second negation
                        inc     a
                        rts
hdPositive              lsr     a                                              ; Three shifts give one eighth of the slope
                        lsr     a
                        lsr     a
                        sta     zTemp02                                        ; Keep the eighth for the two faster turns
                        lda     zTemp05                                        ; Use the same mode that scaled the distance
                        bmi     hdBait                                         ; Baiters can go straight to three eighths
                        lda     zTemp02                                        ; Begin with one eighth
                        lsr     a                                              ; Halve that again
                        sta     zTemp03                                        ; Keep the sixteenth
                        lsr     a
                        lsr     a                                              ; Now we have one sixty-fourth
                        clc
                        adc     zTemp03                                        ; Add four more sixty-fourths
                        sta     zTemp03                                        ; Save the common five sixty-fourths
                        lda     zTemp05                                        ; Which of the two lower rates?
                        beq     hdSlow                                         ; Zero here leaves just the common term
                        lda     zTemp02                                        ; The faster rate adds eight sixty-fourths
hdSlow                  clc
                        adc     zTemp03                                        ; Return either 5/64 or 13/64 of the slope
                        rts

hdBait                  lda     zTemp02                                        ; Start with one eighth of the magnitude
                        asl     a                                              ; Double it
                        clc
                        adc     zTemp02                                        ; Add the original eighth for three eighths
                        rts

; Only active enemies can ram. Count down firing on visible ticks,
; including scatter. The normal bolt pool and leading aim are shared.
swarmAttack             entry
                        ldx     #POD_START                                     ; Test pods first, then their children
saLoop                  cpx     zSwarmEnd                                      ; Have we passed the allocated slots?
                        bcs     saDone
                        lda     landState,x                                    ; Inspect the state for this slot
                        cmp     #DRIFTING                                      ; DRIFTING is the first live state
                        bcc     saNext                                         ; Skip empty slots, arrivals and bursts
                        beq     saPod                                          ; Pods use the larger box and never shoot
                        lda     sprView,x                                      ; Left edge of the five-pixel swarmer
                        clc
                        adc     #2                                             ; Find its centre on screen
                        cmp     #SCREENW                                       ; Reject a negative centre as well as X >= 320
                        bcs     saNext                                         ; Leave the firing timer alone out of view
                        adc     #2                                             ; Carry clear, step to the rightmost pixel
                        sec
                        sbc     zShipX                                         ; Measure from the hull's left edge
                        cmp     #SHIP_W+4                                      ; Check for a shared column
                        bcs     saFire                                         ; Separated horizontally, but we might fire
                        lda     sprY,x                                         ; Top row of the swarmer
                        clc
                        adc     #3                                             ; Move to the last of its four rows
                        sec
                        sbc     zShipY                                         ; Measure from the hull's top
                        cmp     #SHIP_H+3                                      ; Only 0..8 can overlap
                        bcc     saHit                                          ; A ram prevents firing on the same update
saFire                  dec     swarmFire,x                                    ; One more update visible from the ship
                        bne     saNext
                        jsr     swarmCooldown                                  ; Pick the next delay before testing for space
                        jsr     fireBolt                                       ; Try to launch a bolt from the shared pool
                        bra     saNext
saPod                   lda     sprView,x                                      ; Start at the pod's left edge
                        clc
                        adc     #6                                             ; Move to the seventh column
                        sec
                        sbc     zShipX                                         ; Count from the start of the hull
                        cmp     #SHIP_W+6                                      ; Include all possible horizontal overlaps
                        bcs     saNext                                         ; No contact and pods have no guns
                        lda     sprY,x                                         ; Use the top of the pod
                        clc
                        adc     #6                                             ; Move down to the seventh row
                        sec
                        sbc     zShipY                                         ; Measure down from the ship
                        cmp     #SHIP_H+6                                      ; Test both vertical edges at once
                        bcs     saNext
saHit                   inc     zHit                                           ; Latch the hit for combatStep
                        jsr     destroySwarm                                   ; Mark the rammer harmless right away
                        lda     #-1                                            ; A negative offset hides its fragments
                        sta     burstDX,x                                      ; Only draw the ship's explosion
saNext                  inx
                        inx                                                    ; Next word in all of the actor tables
                        bra     saLoop
saDone                  rts

destroySwarm            entry
                        inc     zBaitReset                                     ; Either kill can delay the next baiter
                        lda     #EXPLODING                                     ; Take this one out of the collision tests
                        sta     landState,x
                        lda     #BURST_TICKS                                   ; Keep the slot for all 20 burst updates
                        sta     sprTimer,x
                        cpx     #SWARM_START                                   ; Which kind did we hit?
                        bcs     dsHunter                                       ; A swarmer can score at once
; Keep the one-shot release separate from the burst clock. A smart
; bomb hits before this AI pass, a ram or laser after it.
                        inc     podPending-POD_START,x                         ; Flag just this pod for the next swarmStep
                        rts
dsHunter                dec     zSwarmers                                      ; One fewer swarmer to clear or bring back
                        lda     #150                                           ; Each child earns 150 points
                        jmp     addScore                                       ; Return through the common scoring path

; Join hitTarget's edge scan, preserving its beam bounds.
beamSwarm               entry
                        lda     zTemp01                                        ; Right boundary just beyond the beam
                        clc
                        adc     #5                                             ; Allow for a swarmer's five columns
                        sta     zTemp07                                        ; Keep the adjusted boundary for all swarmers
                        ldx     #POD_START                                     ; Scan the pods and children together
bsLoop                  cpx     zSwarmEnd                                      ; Stop at the first slot never used this life
                        bcs     bsDone
                        lda     landState,x                                    ; Is this a live target?
                        cmp     #DRIFTING
                        bcc     bsNext                                         ; Skip empty slots, arrivals and bursts
                        beq     bsPod                                          ; A pod needs the seven-pixel test
                        lda     zTemp02                                        ; Row of the laser
                        sec
                        sbc     sprY,x                                         ; Offset below the top of the swarmer
                        cmp     #4                                             ; Only offsets 0..3 are part of the sprite
                        bcs     bsNext                                         ; Unsigned compare also excludes negative rows
                        lda     sprView,x                                      ; Left edge relative to the camera
                        clc
                        adc     #5                                             ; First pixel beyond the swarmer
                        cmp     zTemp07                                        ; Compare with beam end plus five
                        bcs     bsNext                                         ; Swarmer starts beyond the beam
                        cmp     zTemp00                                        ; Check the start of the beam too
                        bcc     bsNext
                        beq     bsNext                                         ; Touching edges are still a miss
                        ldy     #11-5                                          ; Allow for six fewer pixels than a baiter
                        bra     bsRank                                         ; Compare against the nearest hit so far
bsPod                   lda     zTemp02                                        ; Same test with the pod's seven rows
                        sec
                        sbc     sprY,x                                         ; Measure from the top of the pod
                        cmp     #7                                             ; Only 0..6 hit
                        bcs     bsNext
                        lda     sprView,x                                      ; Left edge of the pod
                        clc
                        adc     #7                                             ; First pixel past the seven-pixel box
                        cmp     zTemp06                                        ; Use the beam end plus seven
                        bcs     bsNext                                         ; Pod starts beyond the last lit column
                        cmp     zTemp00                                        ; Did the pod end before the laser started?
                        bcc     bsNext
                        beq     bsNext                                         ; Equality gives no shared column either
                        ldy     #11-7                                          ; Adjust seven columns to the common width
bsRank                  jsr     rankTarget                                     ; Rank by the edge the laser reaches first
bsNext                  inx
                        inx                                                    ; Next actor in the table
                        bra     bsLoop
bsDone                  rts
                        END
