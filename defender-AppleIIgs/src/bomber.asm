                        copy    src/globals.asm

BOMBER                  START
                        using   VARIABLES

; WCAIs caps the difficulty at six. The outstanding count includes
; the unspawned group and survives a ship death, independently of landers.
newBombers              entry
                        lda     zWave                                          ; The first call is for wave 2
                        cmp     #6                                             ; Stop increasing the count after wave 6
                        bcc     nbLevel
                        lda     #6                                             ; Use wave 6 for every higher level
nbLevel                 inc     a                                              ; Wave 2 gets three, wave 6 gets seven
                        sta     zBombers                                       ; Remaining bombers include those still due
                        rts

; At the start of a life keep the count and rebuild the formation.
; The renderer still has the old addresses for the final erase.
resetBombers            entry
                        lda     zBombers                                       ; Are any bombers coming back?
                        beq     rbDue                                          ; Leave the timer at zero if none survived
                        lda     #120                                           ; Give the player two seconds before entry
rbDue                   sta     zBomberDue                                     ; All the bombers will arrive together
                        ldx     #BOMBER_START                                  ; First word after the humans
                        stx     zBomberEnd                                     ; No active slots until the timer runs out
rbClear                 stz     landState,x                                    ; Remove old flight and explosion states
                        stz     sprTimer,x                                     ; Cancel unfinished animation timers
                        inx
                        inx                                                    ; Advance one word in both arrays
                        cpx     #POD_START                                     ; Pods start just past the seventh bomber
                        bcc     rbClear
                        rts

; A separate stream keeps the opening and lander shots replayable.
bomberRoll              lda     zBomberSeed                                    ; Advance the bomber's own sequence
                        asl     a
                        asl     a                                              ; Two shifts make four times the seed
                        clc
                        adc     zBomberSeed                                    ; Add the original to get five times the seed
                        inc     a                                              ; Increment even when the seed is zero
                        sta     zBomberSeed                                    ; Remember the full 16 bits
                        xba                                                    ; Bring the high byte down
                        and     #255                                           ; Return a value from 0 to 255
                        rts

; All groups on this wave use the same wave height and frequency.
; Each group has its own direction, speed and starting point.
spawnBombers            lda     zBombers                                       ; How many bombers are still outstanding?
                        sta     zTemp04                                        ; Count them off as we assign slots
                        stz     zPose                                          ; Start all the rolls in the first pose
                        stz     zShade                                         ; Use the first of the three colours
                        stz     zBomberTick                                    ; Start the common assembly clock
                        lda     #BOMBER_BASE                                   ; First pair of compiled bomber sprites
                        sta     zBomberArt
sbAmplitude             jsr     bomberRoll                                     ; Pick a table of vertical offsets
                        and     #31                                            ; Try one of 32 heights
                        cmp     #22                                            ; There are 22 tables to choose from
                        bcs     sbAmplitude                                    ; Reroll 22..31 to give each height equal odds
; Each cycle is 320 signed words. The amplitude starts at 22 pixels.
                        sta     zTemp00                                        ; Save the table number
                        asl     a                                              ; Multiply by four
                        asl     a
                        adc     zTemp00                                        ; Add the original to get five times the number
                        xba                                                    ; Swap bytes to multiply this small value by 256
                        lsr     a                                              ; Halve it for 640 bytes per table
                        sta     zSineBase                                      ; Byte offset of the chosen height in bomberSine
sbFrequency             jsr     bomberRoll                                     ; How often should the path rise and fall?
                        and     #15                                            ; Four bits give 0..15
                        cmp     #15
                        beq     sbFrequency                                    ; Keep 0..14
                        adc     #2                                             ; Carry is clear, so shift the range up by two
                        sta     zFrequency                                     ; Two to sixteen cycles around the world
                        ldx     #BOMBER_START                                  ; Allocate from the first bomber slot
; New velocity and offscreen origin for each formation. The first
; formation takes the remainder, then full groups of three follow.
sbGroup                 jsr     bomberRoll                                     ; Choose the speed for this group
                        and     #7                                             ; Three bits leave 0..7
                        cmp     #7
                        beq     sbGroup                                        ; Discard 7, keeping seven possible speeds
                        adc     #7                                             ; Add seven for 7..13 sixths per update
                        sta     zTemp01                                        ; Keep the speed while we roll the direction
                        jsr     bomberRoll                                     ; Use another draw for east or west
                        and     #1                                             ; Just one bit decides
                        beq     sbDrift                                        ; Zero leaves the positive speed alone
                        lda     #0                                             ; For leftward flight, subtract from zero
                        sec
                        sbc     zTemp01                                        ; Negate the speed in A
                        sta     zTemp01                                        ; Use that signed speed for the whole group
sbDrift                 jsr     bomberRoll                                     ; Pick a slow vertical drift
                        and     #15                                            ; Try 0..15
                        cmp     #15
                        beq     sbDrift                                        ; Keep fifteen choices
                        sec
                        sbc     #7                                             ; Centre them on zero
                        sta     zTemp02                                        ; Drift by -7..7 sixtieths per update
; Leave room for the formation beyond the right edge and before
; the seam. Camera-relative X ranges from 320 to 2371.
                        jsr     bomberRoll                                     ; Choose the group's starting position
                        asl     a                                              ; Eight pixels between possible starting points
                        asl     a
                        asl     a
                        clc
                        adc     #SCREENW                                       ; Start beyond the right edge of the screen
                        adc     zCamX                                          ; Change from screen X to world X
                        sta     zTemp03                                        ; Wrap each member separately at placement
sbHeight                jsr     bomberRoll                                     ; Pick the height around which the group rolls
                        and     #127                                           ; Keep seven bits
                        cmp     #84                                            ; We need 84 possible rows
                        bcs     sbHeight                                       ; Try again if the number is too high
                        adc     #PLAY_TOP+42                                   ; Start 42 rows below the top of play
                        sta     zTemp05                                        ; Hold the base height before adding the curve
                        lda     #4                                             ; Second member starts four pixels up and right
                        sta     zTemp06                                        ; Spacing changes for the third member
sbMember                lda     zTemp03                                        ; Take the current formation point
                        jsr     bomberWrap                                     ; Save the pivot with world wrap applied
                        lda     zTemp01                                        ; Copy the group's horizontal speed
                        sta     bomberDX,x
                        lda     zTemp02                                        ; And its slow vertical drift
                        sta     bomberDY,x
                        stz     bomberFracX,x                                  ; No part of a step left over on either axis
                        stz     bomberFracY,x
                        stz     bomberOffset,x                                 ; Apply the entire first sample of the wave
                        lda     zTemp05                                        ; Begin with the group's current base height
                        sta     bomberY,x
                        jsr     curveY                                         ; Move the pivot onto its sine or cosine path
                        lda     #ARRIVING                                      ; Start with the pieces assembling
                        sta     landState,x
                        lda     #44                                            ; 22 poses at two updates per pose
                        sta     sprTimer,x
                        jsr     bomberOrigin                                   ; Find the drawing and collision boxes
                        inx
                        inx                                                    ; Next two-byte slot
                        dec     zTemp04                                        ; One fewer bomber to place
                        beq     sbDone                                         ; All allocated?
                        lda     zTemp04                                        ; Check how many remain
                        cmp     #3                                             ; A multiple of three begins another group
                        beq     sbMore
                        cmp     #6                                             ; At most six more can follow the first member
                        beq     sbMore
                        lda     zTemp03                                        ; Stay in this group, starting from the last X
                        clc
                        adc     zTemp06                                        ; Move the next member right
                        sta     zTemp03
                        lda     zTemp05                                        ; Move it up by the same amount
                        sec
                        sbc     zTemp06
                        sta     zTemp05
                        lda     #7                                             ; Leave a larger gap to the last member
                        sta     zTemp06
                        bra     sbMember                                       ; Reuse this group's velocity
sbMore                  jmp     sbGroup                                        ; Start another formation with new rolls
sbDone                  stx     zBomberEnd                                     ; X marks the first slot past the last bomber
                        rts

; Advance old bombs before permitting another drop into the same slot.
bomberStep              entry
                        lda     zBombCount                                     ; Are there any bombs still hanging in the air?
                        beq     bsDue
                        jsr     tickBombs                                      ; Test the old bombs and free expired slots
bsDue                   lda     zBomberDue                                     ; Is the formation still due?
                        beq     bsActive                                       ; Zero means no more groups to bring in
                        dec     zBomberDue                                     ; Move a step closer to the arrival
                        beq     bsSpawn
                        rts                                                    ; Still waiting, no bombers to fly yet
bsSpawn                 jmp     spawnBombers                                   ; Set up the whole formation and return
bsActive                ldx     #BOMBER_START                                  ; Check the extent of the allocated slots
                        cpx     zBomberEnd
                        bne     bsReady                                        ; At least one slot to process
                        rts                                                    ; No bombers on this life
; All members enter together. Roll every four updates, drop check
; every two. During assembly just count down to the first roll.
bsReady                 lda     zBomberTick                                    ; Read the formation clock before advancing it
                        cmp     #44                                            ; Wait for the assembly period to finish
                        bcc     bsClock
                        and     #3                                             ; Low two bits are zero every fourth update
                        bne     bsClock
                        jsr     rollPose                                       ; Advance the colour and the rolling pose
bsClock                 inc     zBomberTick                                    ; Advance once for the whole formation
                        bne     bsLoop                                         ; A nonzero clock has not wrapped
                        lda     #44                                            ; At 16-bit wrap skip the assembly period
                        sta     zBomberTick                                    ; Continue counting in normal flight
bsLoop                  lda     landState,x                                    ; Inspect this slot
                        beq     bsNext                                         ; Empty after an earlier explosion
                        cmp     #FLYING                                        ; Has assembly finished?
                        beq     bsFly
                        dec     sprTimer,x                                     ; Advance the entry or burst timer
                        bne     bsNext                                         ; Still animating in place
                        cmp     #ARRIVING                                      ; Which animation just ended?
                        bne     bsEmpty                                        ; An explosion leaves an empty slot
                        lda     #FLYING                                        ; Arrival makes the bomber vulnerable
                        sta     landState,x                                    ; Change state before checking contact
                        jsr     bomberOrigin                                   ; Refresh the hit box for the finished pose
                        bra     bsContact                                      ; It can ram before its first movement
bsEmpty                 stz     landState,x                                    ; Release the finished burst
                        bra     bsNext
bsFly                   jsr     moveBomber                                     ; Follow the curve at the new world position
                        jsr     bomberOrigin                                   ; Move the art and hit box with the pivot
                        lda     zDeath                                         ; Is the ship exploding?
                        bne     bsNext                                         ; Keep moving but skip drops and contact
                        lda     zBomberTick                                    ; Read the clock after the increment
                        lsr     a                                              ; Move its low bit into carry
                        bcc     bsContact                                      ; Check drops only on odd ticks
                        lda     bomberView,x                                   ; Use the rolling pivot for visibility
                        cmp     #SCREENW                                       ; An unsigned test also excludes negative X
                        bcs     bsContact                                      ; An offscreen pivot cannot drop a bomb
bsChance                jsr     bomberRoll                                     ; Make a new percentage roll
                        and     #127                                           ; Try 0..127
                        cmp     #100
                        bcs     bsChance                                       ; Discard 100..127
                        cmp     #97                                            ; Only 97, 98 or 99 will drop a bomb
                        bcc     bsContact
                        jsr     placeBomb                                      ; Try the new bomb before checking for a ram
bsContact               lda     zDeath                                         ; Also check for death on the arrival path
                        bne     bsNext
                        lda     bomberLeft,x                                   ; Left edge of the seven-pixel collision box
                        clc
                        adc     #6                                             ; Advance to its rightmost pixel
                        sec
                        sbc     zShipX                                         ; Measure from the hull's left edge
                        cmp     #SHIP_W+6                                      ; Offsets 0..20 mean the boxes share a column
                        bcs     bsNext                                         ; No horizontal overlap
                        lda     bomberTop,x                                    ; Use the top of the hit box for the same test
                        clc
                        adc     #6                                             ; Bottom pixel of the seven-row box
                        sec
                        sbc     zShipY                                         ; Measure from the hull's top edge
                        cmp     #SHIP_H+6                                      ; Offsets 0..11 mean at least one shared row
                        bcs     bsNext
                        inc     zHit                                           ; Record an impact for combatStep
                        jsr     destroyBomber                                  ; The player still gets the points for a ram
                        lda     #-1                                            ; Negative drift suppresses the enemy burst
                        sta     burstDX,x                                      ; Only show the ship's explosion
bsNext                  inx
                        inx                                                    ; Next bomber slot
                        cpx     zBomberEnd                                     ; Have we reached the end of this formation?
                        bcs     bsDone
                        jmp     bsLoop                                         ; Loop back beyond the short branch range
bsDone                  rts

; One pose uses two addresses, one for each pixel alignment. That
; makes four bytes per pose and 16 * 4 = 64 bytes per colour. The
; hit and art offset tables need just one word per pose.
rollPose                lda     zPose                                          ; Current byte offset into the pose tables
                        inc     a
                        inc     a                                              ; Advance one word
                        and     #30                                            ; Wrap after the sixteenth pose
                        sta     zPose                                          ; Use this pose for every member
                        lda     zShade                                         ; Which colour are we on?
                        clc
                        adc     #64                                            ; Step over a complete set of poses
                        cmp     #192                                           ; Three sets fill 192 bytes
                        bcc     rpShade
                        lda     #0                                             ; Wrap to the first colour
rpShade                 sta     zShade
                        lda     zPose                                          ; Take the word index for the pose
                        asl     a                                              ; Double it to select a pair of addresses
                        clc
                        adc     zShade                                         ; Move into the selected colour set
                        adc     #BOMBER_BASE                                   ; Skip the lander and mutant entries
                        sta     zBomberArt                                     ; Renderer adds the final odd/even choice
                        rts

; Horizontal velocity in sixths, vertical drift in sixtieths.
moveBomber              lda     bomberY,x                                      ; Current height including the last curve sample
                        tay                                                    ; Y holds the whole pixels
                        lda     bomberFracY,x                                  ; A holds the leftover sixtieths
                        clc
                        adc     bomberDY,x                                     ; Add the group's vertical drift
                        bmi     mbUp                                           ; Borrow a row if the fraction went negative
                        cmp     #60                                            ; Have we accumulated a full row?
                        bcc     mbSave                                         ; Keep the part of a row for next time
                        sbc     #60                                            ; Take a whole pixel out of the fraction
                        iny                                                    ; Move down one row
                        bra     mbSave
mbUp                    clc
                        adc     #60                                            ; Borrow 60 sixtieths from the whole position
                        dey                                                    ; Move up to pay for them
mbSave                  sta     bomberFracY,x                                  ; Save a fraction between 0 and 59
                        tya
                        sta     bomberY,x                                      ; The next curve step will add to this height
                        ldy     bomberX,x                                      ; Use Y for the whole X this time
                        lda     bomberFracX,x                                  ; Load the leftover sixths
                        clc
                        adc     bomberDX,x                                     ; Horizontal speed can exceed two pixels
                        bpl     mbRight                                        ; Positive travel needs no borrow
mbLeft                  dey                                                    ; Back up one pixel
                        clc
                        adc     #6                                             ; Replace it with six sixths
                        bmi     mbLeft                                         ; Repeat until the fraction is nonnegative
mbRight                 cmp     #6                                             ; Any whole pixels to spend?
                        bcc     mbX                                            ; Fewer than six sixths remain
                        iny                                                    ; Advance one world pixel
                        sbc     #6                                             ; CMP set carry, so take exactly six
                        bra     mbRight                                        ; Spend the rest the same way
mbX                     sta     bomberFracX,x                                  ; Save a remainder from 0 through 5
                        tya                                                    ; Return the whole coordinate to A
                        jsr     bomberWrap                                     ; Save the pivot X, wrapping at the seam
; At frequency 2 a trip around the world takes us through two whole
; sine waves. Add a quarter turn for the cosine path. At the same X,
; one curve reaches its crest as the other crosses the middle.
; Subtract the previous sample so drift and vertical wrap persist.
curveY                  ldy     zFrequency                                     ; Count how many copies of world X to add
                        txa                                                    ; Use the slot number to stagger neighbours
                        and     #2                                             ; Successive word offsets alternate this bit
                        beq     cyCos
                        lda     #0                                             ; Start the sine at phase zero
                        bra     cySum
cyCos                   lda     #WORLD_W/4                                     ; A quarter turn ahead gives cosine
cySum                   clc
                        adc     bomberX,x                                      ; Add one copy of the current world X
                        dey                                                    ; One fewer to go
                        bne     cySum
cyWrap                  cmp     #WORLD_W                                       ; Reduce the phase to one trip round the world
                        bcc     cyIndex                                        ; Below 2560, ready to look up the height
                        sbc     #WORLD_W                                       ; Subtract one complete cycle
                        bra     cyWrap
cyIndex                 lsr     a                                              ; Divide by four
                        lsr     a
                        and     #$FFFE                                         ; Round down to a word, one per eight pixels
                        clc
                        adc     zSineBase                                      ; Move to the selected amplitude table
                        phx                                                    ; Save our bomber slot before borrowing X
                        tax                                                    ; Index the table in bytes
                        lda     >bomberSine,x                                  ; Long address reaches into the terrain bank
                        plx                                                    ; Recover the bomber slot
                        tay                                                    ; Set aside the new signed sample
                        sec
                        sbc     bomberOffset,x                                 ; Take only the change since the last sample
                        clc
                        adc     bomberY,x                                      ; Add that rise or fall to the drifting height
                        cmp     #PLAY_TOP+4                                    ; Is the pivot above row 36?
                        bcs     cyLow
                        lda     #SCREENH-6                                     ; Reappear at the bottom, on row 194
cyLow                   cmp     #SCREENH-5                                     ; Has it gone below row 194?
                        bcc     cySave
                        lda     #PLAY_TOP+4                                    ; Bring it back to row 36
cySave                  sta     bomberY,x                                      ; Save the wrapped height
                        tya                                                    ; Recover the sample from before the wrap
                        sta     bomberOffset,x                                 ; Subtract it on the next update
                        rts

bomberWrap              bpl     bwHigh                                         ; Negative X means we went off the left end
                        clc
                        adc     #WORLD_W                                       ; Reappear on the right
bwHigh                  cmp     #WORLD_W                                       ; Check the far end as well
                        bcc     bwSave
                        sbc     #WORLD_W                                       ; Carry set, remove one world
bwSave                  sta     bomberX,x                                      ; Keep the pivot in world coordinates
                        rts

; Rolling art and collision origins differ. Use the seven-column hit
; box for both overlap and laser ranking, even on the narrow pose.
bomberOrigin            lda     bomberX,x                                      ; Start at the pivot in world space
                        sec
                        sbc     zCamX                                          ; Measure its distance from the camera
                        bcs     boSide
                        adc     #WORLD_W                                       ; Wrap a negative distance to the right
boSide                  cmp     #WORLD_W/2                                     ; Which copy is nearer the camera's left edge?
                        bcc     boView
                        sbc     #WORLD_W                                       ; Make the far half negative for left clipping
boView                  sta     bomberView,x                                   ; The drop test uses the pivot in screen space
                        ldy     zPose                                          ; Get this pose's byte offset
                        clc
                        adc     hitX,y                                         ; Shift sideways to the hit box
                        sta     bomberLeft,x                                   ; Left edge for rams and lasers
                        lda     bomberY,x                                      ; Vertical pivot
                        clc
                        adc     hitY,y                                         ; Apply the vertical shift for this pose
                        sta     bomberTop,x                                    ; Top of the collision box
boArt                   lda     bomberX,x                                      ; The sprite itself needs a world X
                        clc
                        adc     poseX,y                                        ; Offset the art independently of the hit box
                        bpl     boWorld                                        ; Does the art extend left of world zero?
                        clc
                        adc     #WORLD_W                                       ; Wrap it around the seam
boWorld                 sta     sprX,x                                         ; projectActors will find its screen position
                        lda     bomberY,x                                      ; Start again at the vertical pivot
                        clc
                        adc     poseY,y                                        ; Place the art at the top of this pose
                        sta     sprY,x
                        rts

destroyBomber           entry
; The explosion uses frame zero even if the rolling pose was mirrored.
                        ldy     #0                                             ; Pick the first pose's art offsets
                        jsr     boArt                                          ; Recompute both sprite coordinates
                        lda     bomberView,x                                   ; The pivot already has a screen coordinate
                        clc
                        adc     poseX                                          ; Move left to the first pose's origin
                        sta     sprView,x                                      ; Give the fragments that same starting point
                        inc     zBaitReset                                     ; This kill buys more time before a baiter
                        lda     #EXPLODING                                     ; Remove the bomber from combat immediately
                        sta     landState,x
                        lda     #BURST_TICKS                                   ; Allow 20 updates for the burst
                        sta     sprTimer,x
                        dec     zBombers                                       ; One fewer survivor to clear or respawn
                        lda     #250                                           ; A bomber is worth 250 points
                        jmp     addScore                                       ; Return through the common scoring routine

; Run before the ordinary target scan. Pass the same seven-column
; box used for contact to the shared edge comparison.
beamBombers             entry
                        ldx     #BOMBER_START                                  ; First bomber slot
bbLoop                  cpx     zBomberEnd                                     ; Scan the allocated part of the table only
                        bcs     bbDone
                        lda     landState,x                                    ; Check the state
                        cmp     #FLYING                                        ; Only complete bombers take laser hits
                        bne     bbNext
                        lda     zTemp02                                        ; Row of the beam
                        sec
                        sbc     bomberTop,x                                    ; Count down from the top of the box
                        cmp     #7                                             ; Only rows 0..6 intersect
                        bcs     bbNext                                         ; An unsigned compare rejects negative rows too
                        lda     bomberLeft,x                                   ; Use the hit box's left edge
                        clc
                        adc     #7                                             ; First column beyond the box
                        cmp     zTemp06                                        ; Compare with beam end plus seven
                        bcs     bbNext                                         ; Box starts at or beyond the end of the beam
                        cmp     zTemp00                                        ; Is the box entirely before the beam?
                        bcc     bbNext
                        beq     bbNext                                         ; Touching at the boundary also misses
                        ldy     #11-7                                          ; Allow for four columns less than a baiter
                        jsr     rankTarget                                     ; Compare the first edge in the firing direction
bbNext                  inx
                        inx                                                    ; Advance a word to the next bomber
                        bra     bbLoop
bbDone                  rts

; A newly placed bomb tests contact immediately. It first draws on
; the next update. A full pool skips the drop without losing a hit.
placeBomb               lda     bomberView,x                                   ; Begin at the pivot's visible column
                        sta     zTemp00                                        ; Pass the centre X through scratch space
                        lda     bomberY,x                                      ; A supplies the centre row
                        jsr     bombContact                                    ; Test the ship before looking for a slot
                        bcs     pbDone                                         ; A hit consumes the new bomb
                        ldy     #0                                             ; Try the first bomb slot
pbFind                  lda     bombAge,y                                      ; A live bomb has a nonzero age
                        beq     pbFree                                         ; This slot is free
                        iny
                        iny                                                    ; Move to the next pair of bytes
                        cpy     #BOMB_END                                      ; Tried all sixteen slots?
                        bcc     pbFind
                        rts                                                    ; No space, leave the existing bombs alone
pbFree                  lda     bomberX,x                                      ; Use world X to keep the bomb still
                        sta     bombX,y                                        ; Scrolling will change its screen position
                        lda     bomberY,x                                      ; Freeze the drop height as well
                        sta     bombY,y
                        lda     #1                                             ; Age one is live but still invisible
                        sta     bombAge,y
                        inc     zBombCount                                     ; Remember that tickBombs now has work
pbDone                  rts

; The bomb covers one pixel either side of its centre. Measure from
; the hull to the bomb's bottom and right edges. The extra two pixels
; in each limit allow for the bomb's width and height.
bombContact             inc     a                                              ; Move from centre row to bottom row
                        sec
                        sbc     zShipY                                         ; Measure down from the hull
                        cmp     #SHIP_H+2                                      ; Does any row overlap?
                        bcs     bcMiss                                         ; Negative distances fail this unsigned test
                        lda     zTemp00                                        ; Get the centre column
                        inc     a                                              ; Move to the right edge
                        sec
                        sbc     zShipX                                         ; Measure across from the hull
                        cmp     #SHIP_W+2                                      ; Do the boxes also share a column?
                        bcs     bcMiss
                        inc     zHit                                           ; Latch the impact for the end of the update
                        sec                                                    ; Tell the caller to discard this bomb
                        rts
bcMiss                  clc                                                    ; No contact, the bomb can stay
                        rts

tickBombs               ldx     #BOMB_END-2                                    ; Start at the last of sixteen word slots
tbLoop                  lda     bombAge,x                                      ; Age zero marks a free slot
                        beq     tbNext
                        cmp     #BOMB_LIFE+1                                   ; Ages 2..121 give 120 visible updates
                        bcs     tbGone                                         ; It has already shown its final frame
                        lda     bombX,x                                        ; The bomb stays at its original world X
                        sec
                        sbc     zCamX                                          ; Project it through the new camera
                        bcs     tbView
                        adc     #WORLD_W                                       ; Handle a camera across the seam
tbView                  cmp     #SCREENW                                       ; Is its centre still visible?
                        bcs     tbGone                                         ; Discard it as soon as it leaves the screen
                        sta     bombView,x                                     ; Keep the screen X for drawing
                        sta     zTemp00                                        ; Also pass it to the contact test
                        lda     bombY,x                                        ; The height stays fixed
                        jsr     bombContact                                    ; The ship may have moved into the bomb
                        bcs     tbGone                                         ; A bomb is spent when it hits
                        inc     bombAge,x                                      ; One more update towards expiry
                        bra     tbNext
tbGone                  stz     bombAge,x                                      ; Age zero lets a new drop reuse this slot
                        dec     zBombCount                                     ; One fewer live bomb
tbNext                  dex
                        dex                                                    ; Step back by one word
                        bpl     tbLoop                                         ; Include the bomb at offset zero
                        rts

clearBombs              entry
                        lda     zBombCount                                     ; Any bombs to remove?
                        beq     cbDone
                        stz     zBombCount                                     ; No further contact checks until a new drop
                        ldx     #BOMB_END-2                                    ; Walk back from the last possible bomb
cbLoop                  stz     bombAge,x                                      ; Forget the age but keep the old erase address
                        dex
                        dex                                                    ; Two bytes per age
                        bpl     cbLoop                                         ; Free every slot including the first one
cbDone                  rts
                        END
