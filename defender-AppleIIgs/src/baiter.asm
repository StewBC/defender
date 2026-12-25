                        copy    src/globals.asm

BAITER                  START
                        using   VARIABLES

; Baiters are local to one life and never enter the wave roster.
; Leave sprAddress, baitRows and the burst erase lists for the chase.
resetBaiters            entry
                        lda     #BAITER_DELAY                                  ; Allow eight seconds of flight before entry
                        sta     zBaitDue                                       ; Count updates, not wall clock seconds
                        stz     zBaitReset                                     ; Forget any kill from the previous life
                        ldx     #BAITER_START                                  ; First baiter in the shared actor tables
                        stx     zBaitEnd                                       ; An empty list ends where it begins
rbSlot                  stz     landState,x                                    ; Make the slot available again
                        stz     sprTimer,x                                     ; Cancel an arrival or a burst still in progress
                        inx
                        inx                                                    ; Step over one word
                        cpx     #ACTOR_END                                     ; The baiters are the last eight actors
                        bcc     rbSlot                                         ; Clear them all, even after a short wave
                        rts

; Only called during flight, after lander arrivals and before combat.
; WCAIs checks for expiry before collecting the previous tick's kills.
scheduleBaiter          entry
                        dec     zBaitDue                                       ; One less update until a baiter is due
                        bne     btKills                                        ; No expiry yet, see whether a kill buys time
                        jsr     spawnBaiter                                    ; The clock ran out, try to add one now
                        bra     btReload                                       ; Restart the clock even if all slots were busy
btKills                 lda     zBaitReset                                     ; Did a wave enemy die since the last check?
                        beq     btDone                                         ; Leave the countdown alone if not
btReload                stz     zBaitReset                                     ; One reset covers any number of kills
                        lda     #BAITER_DELAY                                  ; Allow another eight seconds
                        sta     zBaitDue
btDone                  rts

; Reuse only a retired slot. If all eight are busy skip this attempt.
spawnBaiter             ldx     #BAITER_START                                  ; Start at the first possible baiter
sbFind                  lda     landState,x                                    ; A burst still owns its slot
                        beq     sbFound                                        ; Only state zero is free
                        inx
                        inx                                                    ; Each state occupies a word
                        cpx     #ACTOR_END                                     ; Out of slots?
                        bcc     sbFind
                        rts                                                    ; No room, skip this visit
sbFound                 cpx     zBaitEnd                                       ; Have we used this far into the table before?
                        bcc     sbPlace                                        ; Fill a hole without extending the list
                        inc     zBaitEnd
                        inc     zBaitEnd                                       ; Mark the byte just past the new slot
; Store the top left of the 11x4 cell. Its centre is half a screen
; ahead and a quarter screen above the hull, even above the HUD.
sbPlace                 lda     zShipWorld                                     ; Start from the hull's left edge
                        clc
                        adc     #2                                             ; Align the centres, 7 pixels in versus 5
                        ldy     zFacing                                        ; Which way is the player facing?
                        beq     sbRight                                        ; Zero faces right
                        sec
                        sbc     #SCREENW/2                                     ; Place the baiter 160 pixels ahead to the left
                        bra     sbWorld
sbRight                 clc
                        adc     #SCREENW/2                                     ; Or the same distance to the right
sbWorld                 jsr     wrapX                                          ; Save a valid world X even across the seam
                        lda     zShipY                                         ; Measure from the hull's top row
                        sec
                        sbc     #49                                            ; Ship centre +3, baiter top -2, climb 50
                        sta     sprY,x                                         ; Keep negative Y so it can fly down into view
                        lda     #128                                           ; Half a pixel in units of 1/256
                        sta     driftFracX,x                                   ; Start both axes halfway to the next pixel
                        sta     driftFracY,x
                        stz     driftX,x                                       ; Begin at rest
                        stz     driftY,x
                        stz     swarmVX,x                                      ; Clear both slopes used for steering
                        stz     swarmVY,x
                        stz     baitAge-BAITER_START,x                         ; Baiter-only arrays start at local offset 0
                        lda     #BAITER_BASE                                   ; First of the three pairs of drawing routines
                        sta     baitArt-BAITER_START,x                         ; Drawing picks a routine for even or odd X
                        lda     #ARRIVING                                      ; Assemble before chasing or firing
                        sta     landState,x
                        lda     #44                                            ; 22 poses lasting two updates each
                        sta     sprTimer,x
                        jsr     baiterFireTime                                 ; Choose the first firing delay
                        jmp     projectSlot                                    ; Find its screen X in time for the first draw

; Same 0..44 tick window as mutants, with a separate random stream.
; The 65816 has no multiply instruction. Two shifts and an addition
; give five times the seed, with any overflow falling out of the word.
baiterFireTime          lda     zBaitSeed                                      ; Advance only the baiter sequence
                        asl     a                                              ; Two shifts multiply by four
                        asl     a
                        clc
                        adc     zBaitSeed                                      ; Add the seed once more to make five times it
                        inc     a                                              ; Add one and keep the low 16 bits
                        sta     zBaitSeed
                        xba                                                    ; Move the high byte down
                        and     #63                                            ; Try a value from 0 to 63
                        cmp     #45                                            ; Keep the first 45 possibilities
                        bcs     baiterFireTime                                 ; Reroll the rest for equal chances
                        inc     a                                              ; Count the tick on which the timer expires
                        asl     a                                              ; Two IIgs updates per original game tick
                        sta     swarmFire,x                                    ; Wait 2..90 visible updates before trying to fire
                        rts

; Unlike a swarmer, a baiter can cross the top of the playfield.
; The two share steering and movement, but moveDrifter leaves the
; baiter's Y alone when it runs outside the visible rows.
moveBaiters             entry
                        ldx     #BAITER_START                                  ; Visit the first possible baiter
mbLoop                  cpx     zBaitEnd                                       ; Stop just beyond the last slot used
                        bcs     mbDone
                        lda     landState,x                                    ; Inspect the current activity
                        beq     mbNext                                         ; Skip a hole left by a finished burst
                        cmp     #INTERCEPT                                     ; Is this baiter already in pursuit?
                        beq     mbMove
                        dec     sprTimer,x                                     ; Tick down an arrival or explosion
                        bne     mbView                                         ; Still visible, update its screen position
                        cmp     #ARRIVING                                      ; Which of the two just finished?
                        bne     mbFree                                         ; An explosion frees the slot
                        lda     #INTERCEPT                                     ; Assembly is over
                        sta     landState,x                                    ; Ready to chase on the next update
                        bra     mbView                                         ; Project the complete sprite this time
mbFree                  stz     landState,x                                    ; The previous drawing still needs erasing
                        bra     mbNext
mbMove                  lda     baitAge-BAITER_START,x                         ; Count within this pose, from 0 through 5
                        lsr     a                                              ; Put the low bit of the tick in carry
                        bcs     mbHalf                                         ; Odd tick, reuse the last movement
                        jsr     aimBaiter                                      ; Recalculate the course on even ticks
mbHalf                  jsr     moveDrifter                                    ; Move on both halves of the original tick
                        inc     baitAge-BAITER_START,x                         ; One more update in this pose
                        lda     baitAge-BAITER_START,x
                        cmp     #6                                             ; Six updates make one animation frame
                        bcc     mbView                                         ; Keep this pose a little longer
                        stz     baitAge-BAITER_START,x                         ; Restart the clock for the new pose
                        lda     baitArt-BAITER_START,x                         ; Get the current sprite pair
                        clc
                        adc     #4                                             ; Skip the even and odd addresses
                        cmp     #BAITER_BASE+12                                ; Three pairs take twelve bytes
                        bcc     mbFrame                                        ; Still inside the table?
                        lda     #BAITER_BASE                                   ; Wrap to the first pose
mbFrame                 sta     baitArt-BAITER_START,x                         ; Remember which art to use
mbView                  jsr     projectSlot                                    ; Store screen X and advance X to the next slot
                        bra     mbLoop                                         ; projectSlot already stepped over this word
mbNext                  inx
                        inx                                                    ; Here we skipped the slot ourselves
                        bra     mbLoop
mbDone                  rts

; WCBaiter aims a half screen beyond the ship. Use .048 unless
; moving against its facing (.026). Only cap the positive tangent.
aimBaiter               lda     swarmVX,x                                      ; Which way is the baiter travelling?
                        beq     abFast                                         ; At rest, use the stronger turn
                        bmi     abWest                                         ; Going left, leave the speed alone
                        cmp     #2134                                          ; Limit rightward motion to 800 * 8 / 3
                        bcc     abEast
                        lda     #2133                                          ; Largest positive slope in eighths
                        sta     swarmVX,x
abEast                  lda     zFacing                                        ; Moving right, check the ship's facing
                        beq     abFast                                         ; Following a right-facing ship
                        bra     abSlow                                         ; Going against the player, turn more slowly
abWest                  lda     zFacing                                        ; Moving left instead
                        bne     abFast                                         ; Following a left-facing ship
abSlow                  lda     #1                                             ; Select the gentler turn
                        bra     abMode
abFast                  lda     #-1                                            ; Negative selects the baiter's strongest turn
abMode                  sta     zTemp05                                        ; Use the same response on both axes
                        lda     zShipWorld                                     ; Aim from the ship's left edge
                        clc
                        adc     #2                                             ; Align the two centres horizontally
                        sec
                        sbc     sprX,x                                         ; How far away is the ship?
                        bpl     abRoute
                        clc
                        adc     #WORLD_W                                       ; Measure eastward around the world first
abRoute                 cmp     #WORLD_W/2                                     ; Choose the shorter route
                        bcs     abLeft                                         ; Take the left route even on an exact tie
                        adc     #SCREENW/2                                     ; Carry clear, aim 160 pixels past the ship
                        bra     abX
abLeft                  sbc     #WORLD_W+160                                   ; Subtract a world and overshoot to the left
abX                     ldy     swarmVX,x                                      ; Give cubicStep the previous horizontal slope
                        jsr     cubicStep                                      ; Compute travel for one half of a game tick
                        sta     driftX,x                                       ; Keep the step in 1/256 pixels
                        tya                                                    ; Y returns the new slope
                        sta     swarmVX,x                                      ; Use it at the next steering update
                        lda     zShipY                                         ; Now line up vertically with the hull
                        inc     a                                              ; The hull's centre is one row farther down
                        sec
                        sbc     sprY,x                                         ; Vertical distances do not wrap
                        ldy     swarmVY,x                                      ; Pass the vertical slope this time
                        jsr     cubicStep
                        sta     driftY,x                                       ; Keep the step for both half ticks
                        tya
                        sta     swarmVY,x                                      ; Remember the new slope separately
                        rts

; Test the whole hull before allowing fire. The 2x2 shot needs both
; rows in the playfield. Above the field freeze the firing clock.
baiterAttack            entry
                        ldx     #BAITER_START                                  ; Check each baiter after movement
baLoop                  cpx     zBaitEnd                                       ; Reached the end of the active list?
                        bcs     baDone
                        lda     landState,x                                    ; Which state is it in?
                        cmp     #INTERCEPT                                     ; Only a fully assembled baiter is dangerous
                        bne     baNext
                        lda     sprView,x                                      ; Start with its signed screen position
                        clc
                        adc     #5                                             ; Move to the centre column
                        cmp     #SCREENW                                       ; Negative values also fail this unsigned test
                        bcs     baNext                                         ; Centre off screen, freeze its firing timer
                        adc     #5                                             ; Another five takes us to the rightmost pixel
                        sec
                        sbc     zShipX                                         ; Measure from the left edge of the hull
                        cmp     #SHIP_W+10                                     ; Test both horizontal edges with one comparison
                        bcs     baFire                                         ; No contact, but it may still shoot
                        lda     sprY,x                                         ; Use the top of the baiter
                        clc
                        adc     #3                                             ; Add three for its last visible row
                        sec
                        sbc     zShipY                                         ; Measure from the top of the hull
                        cmp     #SHIP_H+3                                      ; Check for at least one shared row
                        bcs     baFire
                        inc     zHit                                           ; Record a hit for the combat pass
                        jsr     destroyBaiter                                  ; Award the ram just like a laser kill
                        lda     #-1                                            ; A negative drift hides the enemy burst
                        sta     burstDX,x                                      ; Only show the player's sparks
                        bra     baNext                                         ; The rammer cannot fire as well
baFire                  lda     sprY,x                                         ; Check the starting row of a possible bolt
                        clc
                        adc     #2                                             ; The bolt starts two rows down
                        cmp     #PLAY_TOP                                      ; Keep its top clear of the HUD
                        bcc     baNext
                        cmp     #SCREENH-1                                     ; Last legal top row is 198
                        bcs     baNext                                         ; Allow for its second row and reject negatives
                        dec     swarmFire,x                                    ; Count only updates when a shot can fit
                        bne     baNext                                         ; Still waiting
                        jsr     baiterFireTime                                 ; Schedule the next attempt even if slots are full
                        jsr     fireBolt                                       ; Try to take one of the eight shared bolt slots
baNext                  inx
                        inx                                                    ; Move on to the next two-byte slot
                        bra     baLoop
baDone                  rts

; A smart bomb, a ram and a laser all come here. Baiters never delay
; the wave bonus and killing one does not postpone the next arrival.
destroyBaiter           entry
                        lda     #EXPLODING                                     ; Make this target harmless at once
                        sta     landState,x
                        lda     #BURST_TICKS                                   ; Keep the slot for the length of the burst
                        sta     sprTimer,x
                        lda     #200                                           ; All three causes earn the same 200 points
                        jmp     addScore                                       ; Return through the common score routine

; The beam covers zTemp00 up to, but excluding, zTemp01. Compare both
; edges at the far side of the 11-pixel box so a baiter partly outside
; the left edge still has a positive coordinate if it can be hit.
beamBaiters             entry
                        ldx     #BAITER_START                                  ; Start with the first baiter
                        lda     zTemp01                                        ; Right end of the beam, one past the last pixel
                        clc
                        adc     #11                                            ; Allow for the width of the target
                        sta     zTemp07                                        ; Keep the adjusted limit for all baiters
bbLoop                  cpx     zBaitEnd                                       ; Stop after the slots we have used
                        bcs     bbDone
                        lda     landState,x                                    ; Ignore gaps, bursts and arrivals
                        cmp     #INTERCEPT
                        bne     bbNext
                        lda     zTemp02                                        ; Row of the laser
                        sec
                        sbc     sprY,x                                         ; Distance below the top of the baiter
                        cmp     #4                                             ; Only offsets 0 through 3 hit
                        bcs     bbNext
                        lda     sprView,x                                      ; Left edge in screen pixels
                        clc
                        adc     #11                                            ; First column past the baiter
                        cmp     zTemp07                                        ; Compare with the adjusted beam end
                        bcs     bbNext                                         ; Target starts beyond the beam
                        cmp     zTemp00                                        ; Check the beam's left edge too
                        bcc     bbNext                                         ; Baiter is beyond the other end
                        beq     bbNext                                         ; Merely touching the edge is also a miss
                        ldy     #0                                             ; Already eleven pixels wide, no adjustment
                        jsr     rankTarget                                     ; Keep the first target in the firing direction
bbNext                  inx
                        inx                                                    ; Advance one word and test the next candidate
                        bra     bbLoop
bbDone                  rts
                        END
