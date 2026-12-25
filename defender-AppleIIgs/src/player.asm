                        copy    src/globals.asm
                        mcopy   src/macros.asm

PLAYER                  START
                        using   GAMEDATA

; The ship has two horizontal positions. zShipWorld tells the enemies
; where to find it in the 2560-pixel world. zShipX tells us where to
; draw it on the 320-pixel screen. The camera makes up the difference.
playerInit              entry
                        stz     zHyper                                         ; Start in ordinary flight
                        stz     zWorldFrac                                     ; No fraction of a pixel left over
                        stz     zVelocity                                      ; The ship starts at rest
                        stz     zAccel                                         ; No acceleration to carry into this life
                        stz     zFacing                                        ; Zero faces right, 12 faces left
                        stz     zSlideSpeed                                    ; Stop any pan from a previous turn
                        stz     zThrust                                        ; Show the small idle flame
                        stz     zAnim                                          ; Restart the hull and flame animation
                        stz     zCamX                                          ; First screen of the world
                        stz     zStarCam                                       ; Start the repeating stars there too
                        lda     #SHIP_RIGHT_X                                  ; Place the hull a quarter of the way across
                        sta     zShipWorld                                     ; With the camera at zero, world X
                        sta     zShipX                                         ; and screen X are the same
                        lda     #SHIP_RIGHT_X*64                               ; The pan keeps 64 steps per pixel
                        sta     zSlide                                         ; Start exactly on the right-facing mark
                        lda     #SHIP_Y                                        ; Height of the top of the hull
                        sta     zShipY
                        rts

playerStep              entry
                        inc     zAnim                                          ; One tick per flight update
                        lda     zAnim
                        cmp     #24                                            ; Six animation steps, four ticks apiece
                        bcc     plInput
                        stz     zAnim                                          ; Back to the first pose

; Sample thrust with the previous facing, as in WCPlayer. Reverse and
; fire take effect immediately. Include taps shorter than one refresh.
plInput                 lda     zHeld                                          ; Include keys that are still down
                        ora     zPressed                                       ; and those pressed since the last poll
                        and     #IN_THRUST                                     ; Isolate the thrust key
                        sta     zThrust                                        ; Share it with the sound and drawing code
                        beq     plCoast                                        ; No thrust, so A is already the target speed 0
                        lda     #5*1024                                        ; Aim for five pixels per update to the right
                        ldx     zFacing                                        ; Which way were we pointing?
                        beq     plPower                                        ; Zero keeps the positive speed
                        lda     #-5120                                         ; Same speed to the left, in 1/1024 pixels
plPower                 ldy     #0                                             ; Use the quicker response under power
                        bra     plSpeed
plCoast                 ldy     #2                                             ; Ease off more slowly when coasting
plSpeed                 pha                                                    ; Keep the target on the stack
                        jsr     engineStep                                     ; Set the engine volume to match the throttle
                        pla                                                    ; Get the target speed back
                        ldx     #zVelocity                                     ; X names the velocity and acceleration pair
                        jsr     ease                                           ; Approach the target a little each update
                        lda     zPressed                                       ; A held reverse key should only flip us once
                        bit     #IN_FLIP                                       ; BIT tests this key without changing A
                        beq     plJump
                        lda     zFacing                                        ; Get the current sprite table offset
                        eor     #12                                            ; Toggle between the two sets of hulls
                        sta     zFacing                                        ; The laser and the camera see the new facing

plJump                  lda     zPressed                                       ; Test for a fresh jump after any reversal
                        bit     #IN_HYPER
                        beq     plVertical                                     ; No jump, so allow normal movement
                        jsr     startJump                                      ; Returns the new world X in A
                        bra     plPosition                                     ; Skip the ordinary slide and thrust step
plVertical              lda     zHeld                                          ; Climb and dive can repeat while held
                        ora     zPressed                                       ; Include quick taps of the vertical controls
                        bit     #IN_UP                                         ; Check up before down
                        beq     plDown
                        lda     zShipY                                         ; Look at the top row of the ship
                        cmp     #PLAY_TOP                                      ; The first 32 rows belong to the HUD
                        beq     plPan                                          ; Already touching its lower edge
                        dec     zShipY                                         ; A smaller row moves the ship up
                        bra     plPan
plDown                  bit     #IN_DOWN                                       ; A still contains both sets of key presses
                        beq     plPan                                          ; No change in height
                        lda     zShipY
                        cmp     #SCREENH-SHIP_H                                ; At Y 194 the sixth row is on line 199
                        beq     plPan                                          ; Leave the whole ship on screen
                        inc     zShipY                                         ; Move down a pixel

; Ease between quarter-screen anchors. Keep the world position separate
; so a flip at rest pans the camera without translating the player.
plPan                   lda     #SHIP_RIGHT_X*64                               ; Facing right, leave room ahead of the nose
                        ldx     zFacing
                        beq     plTarget                                       ; Aim for X 80
                        lda     #SHIP_LEFT_X*64                                ; Facing left, aim for X 240
plTarget                ldx     #zSlide                                        ; Use the slide position and its speed
                        ldy     #4                                             ; Select the pan response
                        jsr     ease                                           ; Same smoothing routine as the throttle
                        lda     zSlide                                         ; Get the new position in 64ths
                        clc
                        adc     #32                                            ; Add half a pixel to round to the nearest
                        lsr     a                                              ; Six shifts divide by 64
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a
                        sta     zShipX                                         ; Save the screen position in whole pixels

; World fraction and velocity are in 1/1024 pixels. Arithmetic shift
; right by ten via XBA and sign extension, including negative steps.
                        lda     zWorldFrac                                     ; Start with the part we could not move last time
                        clc
                        adc     zVelocity                                      ; Add one update of signed travel
                        pha                                                    ; Keep a copy for the whole pixels
                        and     #1023                                          ; Low ten bits hold the new fraction
                        sta     zWorldFrac                                     ; Always between 0 and 1023, even going left
                        pla                                                    ; Recover the full signed step
                        xba                                                    ; Bring bits 8..15 down to the low byte
                        and     #$FF                                           ; Drop the old low byte
                        lsr     a                                              ; Two more shifts leave the top six bits
                        lsr     a
                        cmp     #32                                            ; Bit 5 is now the sign of the original step
                        bcc     plAdvance                                      ; Positive or zero already fits in A
                        ora     #$FFC0                                         ; Fill the upper ten bits with ones for a left step
plAdvance               clc
                        adc     zShipWorld                                     ; Apply the whole pixels to the world position
                        bpl     plPositive                                     ; Nonnegative, so no wrap needed on the left
                        clc
                        adc     #WORLD_W                                       ; Come back in at the far right
                        bra     plPosition
plPositive              cmp     #WORLD_W                                       ; Past the right seam instead?
                        bcc     plPosition                                     ; Inside the world, no correction needed
                        sbc     #WORLD_W                                       ; CMP set carry, so subtract one world
plPosition              sta     zShipWorld                                     ; Keep the wrapped position for collisions
                        sec
                        sbc     zShipX                                         ; Put the ship at its chosen spot on screen
                        bcs     plCamera                                       ; No borrow, so the camera is already in range
                        adc     #WORLD_W                                       ; Wrap the camera independently of the ship
plCamera                sta     zCamX                                          ; The leftmost world pixel we can see
plMod                   cmp     #SCREENW                                       ; Stars repeat every screen width
                        bcc     plStars                                        ; Have we reached their first copy?
                        sbc     #SCREENW                                       ; Strip off one complete screen
                        bra     plMod
plStars                 sta     zStarCam                                       ; Keep just the scroll within the star pattern
                        lda     zHyper                                         ; Did we start a jump this update?
                        beq     plFire                                         ; Otherwise update the normal lasers
; Cocoa fires on a simultaneous jump, then discards the beam.
                        lda     zPressed
                        bit     #IN_FIRE                                       ; Was fire pressed with hyperspace?
                        beq     plClear
                        jsr     playLaser                                      ; Let the player hear the shot
plClear                 jmp     clearLasers                                    ; Remove every beam before reassembly
plFire                  jmp     stepShots                                      ; Return through the laser update

; Fixed-point approximation to the Cocoa cubic at half the tick interval.
; X is the direct page offset of position followed by its slope.
; Y selects thrust, coast or pan. Track 2/3 of the cubic derivative.
; Damped slope change = (target - position - slope) * k
; k = 5/32, 5/64 or 15/128. Integrate the mean of the two slopes.
ease                    sta     zTemp00                                        ; Save the target in case we can snap to it
                        sec
                        sbc     $00,x                                          ; Direct page plus X selects the value to move
                        sta     zTemp01                                        ; Save the signed distance still to go
                        clc
                        adc     #16                                            ; Offset -16..15 so it becomes 0..31
                        cmp     #32                                            ; One unsigned test checks both ends
                        bcs     ezMove                                         ; Still too far to settle
                        lda     $02,x                                          ; Also check the slope in the next word
                        clc
                        adc     #32                                            ; Accept slopes from -32 through 31
                        cmp     #64
                        bcs     ezMove                                         ; Close, but still moving too fast
                        lda     zTemp00                                        ; Both tests passed
                        sta     $00,x                                          ; Settle exactly on the target
                        stz     $02,x                                          ; Stop the small oscillations
                        rts

; The 65816 shifts zeros in from the left with LSR. For a signed
; divide by two, CMP #$8000 copies the sign into carry and ROR rolls
; it back into bit 15. Repeat the pair for each power of two.
ezMove                  lda     zTemp01                                        ; Get the remaining distance back
                        sec
                        sbc     $02,x                                          ; Allow for motion we already have
                        sta     zTemp02                                        ; Save the correction before scaling
                        cmp     #$8000                                         ; Put its sign bit into carry
                        ror     a                                              ; Divide by 2, keeping the sign
                        cmp     #$8000
                        ror     a                                              ; Now we have a quarter of the correction
                        cpy     #4                                             ; Sliding to the other side of the screen?
                        beq     ezSlide
                        clc
                        adc     zTemp02                                        ; Add back the whole to make five quarters
                        cpy     #2                                             ; Are we coasting?
                        bne     ezRound                                        ; Under power, keep all five quarters
                        cmp     #$8000
                        ror     a                                              ; Coasting uses half as much correction
                        bra     ezRound
ezSlide                 cmp     #$8000                                         ; A still holds a quarter of the correction
                        ror     a                                              ; Reduce it to an eighth
                        cmp     #$8000
                        ror     a                                              ; And then a sixteenth
                        eor     #$FFFF                                         ; Complement the bits and use carry
                        sec                                                    ; to supply the extra 1 for negation
                        adc     zTemp02                                        ; Whole minus 1/16 leaves about 15/16
ezRound                 clc
                        adc     #4                                             ; Add half the divisor for rounding
                        cmp     #$8000                                         ; Divide by eight with three signed shifts
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a                                              ; This is the change to the slope
                        clc
                        adc     $02,x                                          ; Add it to the old slope
                        sta     zTemp02                                        ; Keep the new slope for the next update
                        clc
                        adc     $02,x                                          ; Old plus new gives twice the average slope
                        sta     zTemp01                                        ; Save their sum before choosing the rate
                        cpy     #0                                             ; Thrust uses the full sum
                        beq     ezAdd                                          ; Go straight to the common scale factor
                        cmp     #$8000
                        ror     a                                              ; Coast and pan both start with half
                        cpy     #4                                             ; Is this the camera slide?
                        bne     ezAdd                                          ; Coast keeps the half
                        clc
                        adc     zTemp01                                        ; For pan, add the full sum back
                        cmp     #$8000
                        ror     a                                              ; Halve again to get three quarters
ezAdd                   clc
                        adc     #16                                            ; Round before the common divide by 32
                        cmp     #$8000                                         ; Five signed shifts turn slope into travel
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        cmp     #$8000
                        ror     a
                        clc
                        adc     $00,x                                          ; Advance by this update's share
                        sta     $00,x                                          ; Save either the velocity or the slide position
                        lda     zTemp02                                        ; Recover the new slope
                        sta     $02,x                                          ; Store it alongside the value we just moved
                        rts

; Sprite bank dispatch index = part + facing + frame*4 + parity*2.
; Exhaust is bottom-aligned and runs backwards at twice the hull rate.
hullFrame               dc      i2'0,0,4,4,8,8'                                ; Each hull pose lasts two table entries
engineFrame             dc      i2'0,8,4,0,8,4'                                ; Run through the three flame poses twice
drawPlayer              entry
                        lda     zShipY                                         ; Start at the top of the hull
                        asl     a                                              ; Two bytes per screen row address
                        tax
                        lda     dt_rows,x                                      ; Look up the row in bank $01
                        sta     zTemp00                                        ; Both parts will use this address
                        lda     zAnim                                          ; Animation counts from 0 to 23
                        lsr     a                                              ; Halve the count before selecting a pair
                        and     #$FFFE                                         ; Offsets 0, 2, ... 10 each last four ticks
                        tax
                        lda     hullFrame,x                                    ; Pick one of three pairs of hull addresses
                        clc
                        adc     zFacing                                        ; Skip the right-facing set if we point left
                        sta     zTemp01                                        ; Save the table offset until we know odd/even
                        lda     zShipX                                         ; Give drawPart the left edge in pixels
                        jsr     drawPart                                       ; Paint the hull first
                        lda     zAnim                                          ; Rebuild the same index for the flame
                        lsr     a
                        and     #$FFFE
                        tax
                        lda     engineFrame,x                                  ; Use the faster animation sequence
                        clc
                        adc     zFacing                                        ; Point the exhaust the same way as the hull
                        adc     #24                                            ; Skip all 12 hull addresses
                        ldy     #2                                             ; The idle flame is two pixels wide
                        ldx     zThrust                                        ; Are we under power?
                        beq     dpIdle                                         ; No, keep the little flame
                        adc     #24                                            ; Step over the idle set to the thrust set
                        ldy     #15                                            ; Full exhaust reaches 15 pixels behind us
dpIdle                  sta     zTemp01                                        ; Keep the selected pair of flame addresses
                        sty     zTemp02                                        ; Remember how far back the flame reaches
                        lda     zShipX                                         ; Start from the left edge of the hull
                        ldx     zFacing
                        bne     dpLeft                                         ; Facing left puts the flame on the right
                        sec
                        sbc     zTemp02                                        ; Otherwise back up by the width of the flame
                        bra     dpStart
dpLeft                  clc
                        adc     #SHIP_W                                        ; Start just past the right edge of the hull
dpStart                 pha                                                    ; Keep the flame position while we plan erasure
                        lda     zShipX                                         ; Which part is farther left?
                        ldx     zFacing
                        bne     dpCache                                        ; Facing left, erase from the hull
                        sec
                        sbc     zTemp02                                        ; Facing right, erase from the start of the flame
dpCache                 lsr     a                                              ; Two screen pixels share each byte
                        clc
                        adc     zTemp00                                        ; Add the top row's offset
                        sta     zShipAddress                                   ; blankShip uses this address next time
                        lda     zTemp00                                        ; Back to the top row of the hull
                        clc
                        adc     #160                                           ; One row down puts the shorter flame in line
                        sta     zTemp00                                        ; Use this row for the fall through to drawPart
                        pla                                                    ; Recover the flame's X in pixels

; Each pose has two drawing routines. The first starts in the left
; half of a byte. The second has the art shifted right by one pixel.
drawPart                lsr     a                                              ; Halve X, leaving the odd bit in carry
                        bcc     dpEven                                         ; Even X uses the first address
                        inc     zTemp01
                        inc     zTemp01                                        ; Skip a two-byte address for odd X
dpEven                  clc
                        adc     zTemp00                                        ; Add the byte offset within the row
                        tay                                                    ; Y tells the sprite where to draw
                        ldx     zTemp01                                        ; X selects a two-byte address in that bank
                        jsl     playerBlit                                     ; Call across banks into the compiled sprites
                        rts

                        END
