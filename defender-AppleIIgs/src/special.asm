                        copy    src/globals.asm

SPECIAL                 START
                        using   VARIABLES

; Sweep before movement. Test the pivot in the old camera, including
; arrivals and newly converted mutants whose views may be out of date.
smartBomb               entry
                        lda     zSmart                                         ; Any smart bombs left?
                        bne     smUse                                          ; Spend one on a fresh press of P
                        rts                                                    ; Empty stock, leave the enemies alone
smUse                   dec     zSmart                                         ; Even a clear screen costs one bomb
                        inc     smartActive                                    ; Start at one so zero still means no sweep
                        ldx     #0                                             ; Begin with the first lander
smLoop                  cpx     #HUMAN_START                                   ; Reached the human slots?
                        bne     smState                                        ; Stay in the enemy tables
                        ldx     #BOMBER_START                                  ; Jump over all ten humans
smState                 lda     landState,x                                    ; Look at the state shared by the enemy types
                        beq     smNext                                         ; Unused slot
                        cmp     #EXPLODING                                     ; An earlier hit may still be on screen
                        beq     smNext                                         ; Never score the same kill twice
                        cpx     #BOMBER_START                                  ; Landers and mutants come before bombers
                        bcc     smWide                                         ; Use the centre of their seven-pixel hull
                        cpx     #POD_START                                     ; Pods start just beyond the bomber slots
                        bcs     smPod
                        lda     bomberX,x                                      ; Use the pivot the bomber rolls around
                        bra     smView                                         ; It already gives us the centre
smPod                   cpx     #SWARM_START                                   ; Pod or something smaller?
                        bcc     smWide                                         ; Pods also span seven pixels
                        lda     #2                                             ; Swarmer centre is two pixels in from the left
                        cpx     #BAITER_START                                  ; Is this actually a baiter?
                        bcc     smOffset                                       ; Keep the swarmer offset
; A baiter can enter entirely above the field.
                        lda     sprY,x                                         ; Start with the baiter's signed top row
                        clc
                        adc     #2                                             ; Find the centre of its four rows
                        cmp     #PLAY_TOP                                      ; Above the playfield?
                        bcc     smNext                                         ; Leave that baiter alone
                        cmp     #SCREENH                                       ; An unsigned comparison also catches negatives
                        bcs     smNext                                         ; A negative centre reads as a very large row
                        lda     #5                                             ; Halfway along the eleven-pixel body
                        bra     smOffset
smWide                  lda     #3                                             ; Three pixels in from the left edge
smOffset                clc
                        adc     sprX,x                                         ; Turn the sprite origin into a world centre
smView                  sec
                        sbc     zCamX                                          ; Measure from the camera before the ship moves
                        bcs     smRight                                        ; No borrow, check the other end of the world
                        adc     #WORLD_W                                       ; Bring the centre round to the right
smRight                 cmp     #WORLD_W                                       ; Adding half a sprite may cross the other seam
                        bcc     smCheck
                        sbc     #WORLD_W                                       ; Subtract a world with carry already set
smCheck                 cmp     #SCREENW                                       ; Only centres in columns 0..319 count
                        bcs     smNext                                         ; A sliver of a wing is not enough
                        cpx     #BOMBER_START                                  ; Choose the usual kill routine for this slot
                        bcs     smFleet
                        jsr     destroyEnemy                                   ; Release any human and score the lander or mutant
                        bra     smBurst
smFleet                 cpx     #POD_START                                     ; Is this one of the rolling bombers?
                        bcs     smDrift
                        jsr     destroyBomber                                  ; Take it out of the formation
                        bra     smBurst                                        ; Give every victim a drifting burst
smDrift                 cpx     #BAITER_START                                  ; Pods and swarmers share a kill routine
                        bcs     smBait
                        jsr     destroySwarm                                   ; Pods will open in the upcoming AI pass
                        bra     smBurst
smBait                  jsr     destroyBaiter                                  ; Remove a baiter without changing the wave count
; smartActive starts at 1, so a sweep with three kills ends at 4.
; The enemy update still runs after the sweep. Give the burst one
; extra tick so it starts with the same picture as a laser kill.
smBurst                 jsr     scatterBurst                                   ; Choose horizontal and vertical drift
                        inc     smartActive                                    ; Count another kill in this sweep
                        inc     sprTimer,x                                     ; The upcoming enemy pass will subtract one
smNext                  inx
                        inx                                                    ; Advance to the next two-byte slot
                        cpx     #ACTOR_END                                     ; Have we checked the last baiter?
                        bcs     smDone                                         ; Now decide how many fragments we can draw
                        jmp     smLoop                                         ; Jump back to scan the remaining enemies
; Above eight simultaneous kills, sample every second, fourth or
; eighth fragment. Preserve the full lifetime and every actor range.
smDone                  lda     smartActive                                    ; Includes the initial one for the active sweep
                        cmp     #2                                             ; Two means we actually hit something
                        bcc     smReturn                                       ; No kills, no explosion sound
                        lda     #SFX_LANDERDIE                                 ; Share one sound among all the victims
                        jsr     playEffect
                        lda     smartActive                                    ; Use the kill count plus one again
                        cmp     #10                                            ; Nine kills or more?
                        bcc     smReturn                                       ; Up to eight kills need no further thinning
                        ldx     #4                                             ; 9..16 kills, draw every other fragment
                        cmp     #18                                            ; At least 17 kills?
                        bcc     smDensity
                        ldx     #8                                             ; 17..32 kills, draw one out of four
                        cmp     #34                                            ; At least 33 kills?
                        bcc     smDensity
                        ldx     #16                                            ; Draw one out of eight in the busiest case
smDensity               lda     smartAge                                       ; Is the previous sweep still visible?
                        beq     smSave                                         ; No earlier limit to preserve
                        cpx     smartStride                                    ; A larger stride draws fewer fragments
                        bcc     smTime                                         ; Keep the sparser pattern if sweeps overlap
smSave                  stx     smartStride                                    ; frags.asm scales this to a byte step
smTime                  lda     #BURST_TICKS                                   ; Keep the limit for a whole explosion
                        sta     smartAge                                       ; combatStep counts it down each update
smReturn                rts

; Independent stream. Rejection sampling keeps the camera, height and
; survival roll in range without biasing the first part of the world.
jumpRoll                lda     jumpSeed                                       ; Use the jump's own random sequence
                        xba                                                    ; Move the low byte into the high half
                        and     #$FF00                                         ; Multiply by 256, dropping overflow
                        sta     zTemp00                                        ; Keep this term while forming the other five
                        lda     jumpSeed                                       ; Back to the original seed
                        asl     a
                        asl     a                                              ; Two shifts make four times the seed
                        clc
                        adc     jumpSeed                                       ; Add the original for five
                        clc
                        adc     zTemp00                                        ; Combine 256 and 5 for a multiplier of 261
                        inc     a                                              ; Add one even if the seed was zero
                        sta     jumpSeed                                       ; Save the new 16-bit value and return it in A
                        rts

; playerStep already handled reverse. Return the wrapped world X to
; its normal camera and star projection, bypassing thrust and slide.
startJump               entry
                        inc     zHyper                                         ; Start at pose clock 1 on this very update
                        lda     jumpSeed                                       ; Take the current jump seed
                        eor     zFrame                                         ; Mix in when the player pressed Q
                        sta     jumpSeed
                        stz     zWorldFrac                                     ; Leave the old fractional motion behind
                        stz     zVelocity                                      ; Arrive at rest
                        stz     zAccel                                         ; Do not accelerate out of the jump
                        stz     zSlideSpeed                                    ; Stop any slide from reversing
                        stz     zThrust                                        ; Start with the idle flame
                        lda     #SHIP_RIGHT_X                                  ; Facing right puts us at X 80
                        ldx     zFacing
                        beq     sjAnchor                                       ; Use the right-facing position
                        lda     #SHIP_LEFT_X                                   ; Facing left puts us at X 240
sjAnchor                sta     zShipX                                         ; Settle at once on the chosen side
                        asl     a                                              ; Six shifts convert pixels to 64ths
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        sta     zSlide                                         ; Keep the next pan from snapping us back
sjCamera                jsr     jumpRoll                                       ; Choose a random left edge for the camera
                        lsr     a                                              ; Use the upper twelve bits of the roll
                        lsr     a
                        lsr     a
                        lsr     a
                        cmp     #WORLD_W                                       ; Does this screen start inside the world?
                        bcs     sjCamera                                       ; Retry values 2560..4095
                        adc     zShipX                                         ; Carry is clear, so add the hull offset
                        cmp     #WORLD_W                                       ; The screen may straddle the world seam
                        bcc     sjWorld
                        sbc     #WORLD_W                                       ; Bring the hull back into 0..2559
sjWorld                 pha                                                    ; Keep its world X while we pick a height
sjY                     jsr     jumpRoll                                       ; Make a separate roll for the top of the ship
                        xba                                                    ; Move the upper byte down
                        and     #255                                           ; Use just those eight bits
                        cmp     #SCREENH-PLAY_TOP-SHIP_H-SHIP_H                ; Allow six rows above the highest jump
                        bcs     sjY                                            ; Accept offsets 0..155 only
                        adc     #PLAY_TOP+SHIP_H                               ; Add the HUD and one hull height
                        sta     zShipY                                         ; The top of the hull lands on row 38..193
                        pla                                                    ; Return the new world X to playerStep
                        rts

; After the jump update, only age assemblies, explosions and debris.
; Never count down a patrol, mutant age, scatter timer or projectile.
; Return carry set while waiting or on failure, clear to resume play.
jumpStep                entry
                        ldy     zDebris                                        ; Use Y as a busy flag, starting with debris
                        ldx     #ACTOR_END-2                                   ; Visit the last actor first
jhLoop                  cpx     #BOMBER_START                                  ; The human slots have their own state table
                        bcs     jhEnemy                                        ; Bombers and everything after them are enemies
                        cpx     #HUMAN_START
                        bcc     jhEnemy                                        ; So are landers and mutants
                        lda     sprTimer,x                                     ; Humans only use this timer for a burst
                        beq     jhNext                                         ; No burst, no work
                        dec     sprTimer,x                                     ; Advance the human burst one update
                        bra     jhBusy                                         ; Allow its last erase before resuming
jhEnemy                 lda     landState,x                                    ; Check the shared enemy state
                        cmp     #EXPLODING                                     ; Is it breaking up?
                        bne     jhEntry
                        dec     sprTimer,x                                     ; Tick only the explosion clock
                        bne     jhBusy                                         ; More of the burst to come
                        stz     landState,x                                    ; Retire the slot at the end of the burst
                        bra     jhBusy                                         ; Count this update as busy too
jhEntry                 cmp     #ARRIVING                                      ; Is it still assembling?
                        bne     jhNext                                         ; Freeze everything else in its present state
                        dec     sprTimer,x                                     ; One fewer update until fully assembled
                        bne     jhBusy                                         ; Still building the sprite
                        lda     #INTERCEPT                                     ; Start with the baiter's chase state
                        cpx     #BAITER_START                                  ; Use the slot to identify the enemy type
                        bcs     jhLive                                         ; A baiter can now chase the player
                        cpx     #SWARM_START                                   ; Did a returning swarmer finish arriving?
                        bcc     jhPod                                          ; Lower slots belong to other types
                        lda     #46                                            ; Allow 46 updates for the initial scatter
                        sta     sprTimer,x                                     ; This timer will wait until play resumes
                        lda     #SCATTER                                       ; Scatter before pursuing the ship
                        bra     jhLive
jhPod                   lda     #DRIFTING                                      ; A pod starts out drifting
                        cpx     #POD_START                                     ; Is X in the pod slots?
                        bcs     jhLive
                        cpx     #BOMBER_START                                  ; Check for a rolling bomber
                        bcc     jhLander                                       ; Only landers and mutants remain
                        lda     #44                                            ; Start the formation clock at the end of entry
                        sta     zBomberTick
                        lda     #FLYING                                        ; Ready to fly once the jump is over
                        bra     jhLive
jhLander                lda     #APPROACH                                      ; A lander heads towards patrol height
                        ldy     mutantFrame,x                                  ; Mutants share these slots but have their own art
                        beq     jhLive                                         ; Zero means an ordinary lander
                        lda     #HUNT                                          ; A mutant hunts the ship immediately
jhLive                  sta     landState,x                                    ; Remember what to do when play resumes
jhBusy                  ldy     #1                                             ; At least one effect advanced this update
jhNext                  dex
                        dex                                                    ; Back up one word in every actor table
                        bpl     jhLoop                                         ; Include slot zero
                        lda     zHyper                                         ; How far through reassembly are we?
                        cmp     #HYPER_TICKS                                   ; Allow 32 updates including the jump itself
                        bcc     jhAdvance                                      ; Still working through the hull poses
                        cpy     #0                                             ; Are any other effects keeping us here?
                        beq     jhReturn                                       ; All clear, decide the outcome
                        cmp     #HYPER_TICKS+1                                 ; At 33 planJump stops preparing new poses
                        bcs     jhHold                                         ; Hold there while the other effects run
jhAdvance               inc     zHyper                                         ; Step to the next tick of the animation
jhHold                  sec                                                    ; Tell combatStep to skip normal play
                        rts
jhReturn                stz     zHyper                                         ; End the jump before testing survival
jhRoll                  jsr     jumpRoll                                       ; Choose a percentage from the private sequence
                        xba                                                    ; Use the high byte again
                        and     #127                                           ; Seven bits give 128 possible values
                        cmp     #100                                           ; Only 0..99 are useful
                        bcs     jhRoll                                         ; Roll again for the remaining 28
                        cmp     #67                                            ; The first 67 outcomes survive
                        bcc     jhSuccess                                      ; Carry clear lets combatStep resume play
                        inc     zHit                                           ; INC leaves carry set for the normal death path
jhSuccess               rts
                        END
