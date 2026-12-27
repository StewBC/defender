                        copy    src/globals.asm                                ; Game limits and direct page offsets
                        mcopy   src/game.mac                                   ; Use the same register macros as the game loop

; The effects have their own 64K bank. The main loop reaches us with JSL and
; we return with RTL. Set the data bank to match the code when we need the
; local tables. A leading > gives the full address for data elsewhere.
FRAGMENTS               START   EFFECTS                                        ; Put code and fragment tables in the same bank
                        using   GAMEDATA                                       ; Screen row addresses live in the main bank
                        using   VARIABLES                                      ; Actor positions and timers live there too

; X is the actor offset, A the exclusive limit. Leave erase addresses
; untouched until the beam has passed the old and new footprints.
erasePieces             entry
                        phb                                                    ; Save the caller's data bank
                        phk                                                    ; Push the bank we're executing in
                        plb                                                    ; Use it to read the fragment lists
                        sta     zTemp00                                        ; Remember the first offset past the old list
                        ldy     fxStart,x                                      ; Start at this actor's slice of the array
                        short   m                                              ; Each saved address covers two screen pixels
                        lda     #0                                             ; Set both to colour 0
epLoop                  ldx     fxAddress,y                                    ; X gets the old offset within bank $01
                        sta     SCREEN_ROW_BASE,x                              ; Clear the whole byte before background repairs
                        iny
                        iny                                                    ; Advance one two-byte address
                        cpy     zTemp00
                        bcc     epLoop                                         ; Stop just short of the limit passed in A
                        long    m                                              ; Restore 16-bit operations
                        plb                                                    ; Restore the caller's data bank
                        rtl                                                    ; Return across the bank boundary

; X picks the actor and A tells us where its new list ends. Each pair of
; pixels has an ink byte and a mask. To draw red on the left only, AND with
; $0F to save the right pixel, then OR with $20 to put in the red.
paintPieces             entry
                        phb                                                    ; Save the game bank as we did for erasing
                        phk
                        plb                                                    ; Read the lists in the effects bank
                        sta     zFXEnd                                         ; Save the end while A is free for the pixels
                        ldy     fxStart,x                                      ; Look up the first record for this slot
pfLoop                  lda     fxNextAddress,y                                ; Where will this pair of pixels go?
                        sta     fxAddress,y                                    ; Keep that address for the next erase
                        tax                                                    ; Index screen memory with it
                        short   m                                              ; A byte holds the two colours side by side
                        lda     SCREEN_ROW_BASE,x                              ; Read the pixels already on the screen
                        and     fxPacked+1,y                                   ; High byte of the packed word says what to keep
                        ora     fxPacked,y                                     ; Low byte supplies the new colours
                        sta     SCREEN_ROW_BASE,x                              ; Write the combined pair back
                        long    m                                              ; Use word loads for the next address
                        iny
                        iny                                                    ; Advance past the mask and ink together
                        cpy     zFXEnd
                        bcc     pfLoop                                         ; Paint every surviving piece
                        plb                                                    ; Leave the game tables accessible on return
                        rtl

; Use one extra fragment list for the hull. Prepare before sorting,
; but leave the old list live through the wait, including the last
; erase when play resumes or the jump fails. Two updates per phase.
; A counts updates from 1. Each facing has 15 poses, from scattered pixels
; to a complete ship. The last pose lasts an extra pair of updates. The two
; possible ship positions leave enough room on both sides, so we only need
; to clip vertically.
planJump                entry
                        cmp     #HYPER_TICKS+1                                 ; Are we waiting for other effects after step 32?
                        bcs     pjDone                                         ; No more jump pixels to plan
                        dec     a                                              ; Make the first update number zero
                        lsr     a                                              ; Each pair of updates selects the same pose
                        cmp     #15                                            ; Steps 31 and 32 would pick a sixteenth pose
                        bcc     pjSide
                        dec     a                                              ; Hold the complete hull at pose 14
pjSide                  ldx     zFacing                                        ; Which way is the ship facing?
                        beq     pjPhase                                        ; Right uses the first set of poses
                        clc
                        adc     #15                                            ; Left starts after all 15 right-facing poses
pjPhase                 sta     zTemp00                                        ; Save the pose number
                        xba                                                    ; Exchange bytes to multiply a small number by 256
                        sta     zTemp01                                        ; Keep the large part of the table offset
                        lda     zTemp00                                        ; Get the pose number back
                        asl     a
                        asl     a
                        asl     a                                              ; Three shifts give another eight times the pose
                        clc
                        adc     zTemp01                                        ; 256 + 8 gives 44 pixels at six bytes each
                        tax                                                    ; X points at the first pixel in jumpArt
                        adc     #HULL_PIXELS*6                                 ; Advance a whole pose to find its end
                        sta     zTemp00                                        ; Stop X here even if we clip some pixels
                        lda     zShipX                                         ; Screen position of the hull's left edge
                        lsr     a                                              ; Both anchors are even, so divide by two
                        sta     zTemp01                                        ; Keep the screen byte column
                        phb                                                    ; Save the caller's bank
                        phk
                        plb                                                    ; Select our local address and mask lists
                        ldy     fxStart+ACTOR_END                              ; Use the extra slot reserved for the ship
pjPixel                 lda     >jumpArt,x                                     ; Read the pixel's row relative to the ship
                        clc
                        adc     zShipY                                         ; Add the hull's screen row
                        cmp     #PLAY_TOP
                        bcc     pjSkip                                         ; Skip anything that would touch the HUD
                        cmp     #SCREENH
                        bcs     pjSkip                                         ; Or fall off the bottom of the screen
                        cmp     zCeiling                                       ; Does this piece reach above the ship group?
                        bcs     pjBottom
                        sta     zCeiling                                       ; Include it in the rows the beam must pass
pjBottom                cmp     zFloor                                         ; Is it below the last included row?
                        bcc     pjRow                                          ; Already inside the group
                        inc     a                                              ; The lower bound points one row past the paint
                        sta     zFloor
                        dec     a                                              ; Return to the actual row of this pixel
pjRow                   asl     a                                              ; Double the row to index a table of words
                        phx                                                    ; Save our place in the artwork
                        tax
                        lda     >dt_rows,x                                     ; Fetch the row address from the main bank
                        plx                                                    ; Return X to the same pixel record
                        clc
                        adc     zTemp01                                        ; Add the ship's byte column
                        adc     >jumpArt+2,x                                   ; Then the horizontal spread of this piece
                        sta     fxNextAddress,y                                ; Save the destination for the drawing pass
                        lda     >jumpArt+4,x                                   ; Take mask and ink together
                        sta     fxPacked,y                                     ; Use the same Y for both parallel lists
                        iny
                        iny                                                    ; Advance the output only for a visible pixel
pjSkip                  txa                                                    ; Get the input offset even if we clipped
                        clc
                        adc     #6                                             ; Skip row, byte column and packed colours
                        tax
                        cpx     zTemp00                                        ; Reached the end of these 44 records?
                        bcc     pjPixel
                        plb                                                    ; Put the caller's bank back
                        tya                                                    ; Y is now just past the last visible pixel
                        sta     >fxNextLimit+ACTOR_END                         ; Tell paintPieces how far to go for the ship
pjDone                  rtl

; Compute the phase and world drift before the raster wait. The DBR
; still points at the game bank on entry. Keep zTemp06/07 for the old
; footprint. The table gives both alignments of each five by four cut.
; Return the row just below the visible pieces in A, or zero if nothing can
; be seen. The caller combines this range with the area we painted last
; time, so a departing burst still gets erased.
prepareFX               entry
                        lda     >sprView,x                                     ; Signed screen X can start off the left edge
                        sta     zTemp00                                        ; Keep it in pixels until we know the alignment
                        lda     >sprY,x                                        ; Start at the actor's top row
                        sta     zTemp01
                        lda     >fxKind,x                                      ; Pick the table for this kind of actor
                        sta     zTemp02                                        ; This is a byte offset into fxStage
                        lda     #6                                             ; Each input record holds three words
                        sta     zTemp03                                        ; Normally read all six bytes before moving on
                        cpx     #HUMAN_START
                        bcs     fxOthers                                       ; Only landers can have changed into mutants
                        lda     >mutantFrame,x                                 ; Check the current art for this shared slot
                        beq     fxEnemy                                        ; Zero means this is still a lander
                        lda     #100                                           ; Skip 25 poses with two word offsets apiece
                        sta     zTemp02                                        ; Use the mutant table for this actor
                        bra     fxEnemy
fxOthers                cpx     #BOMBER_START                                  ; Separate humans from the other enemy slots
                        bcs     fxEnemy                                        ; Bombers and later slots use enemy effects
                        lda     #HUMAN_BURST+1                                 ; Human pieces spread out from the first pose
                        sec
                        sbc     >sprTimer,x                                    ; Subtract time left to get the burst age
                        and     #$FFFE                                         ; Use one pose per pair of updates
                        asl     a                                              ; Four bytes per pose for even and odd starts
                        bra     fxPhase                                        ; No drift to add for a human
fxEnemy                 lda     >landState,x                                   ; Is the enemy coming together or flying apart?
                        cmp     #EXPLODING
                        beq     fxBursting                                     ; An explosion needs a direction and speed too
; Advance before drawing, as in WCImplosionFX. Two updates per pose.
                        lda     >sprTimer,x                                    ; Assembly runs from scattered to whole
                        dec     a                                              ; Timers 44 and 43 both select pose 21
                        and     #$FFFE                                         ; Pair adjacent timer values
                        asl     a                                              ; Turn the pair into a four-byte table step
                        bra     fxPhase
fxBursting              lda     >burstDX,x                                     ; A negative X drift marks a collision
                        bpl     fxScatter                                      ; Ordinary explosions have drift table offsets
; A ram has only the player explosion. The normal kill still handles
; the score, cargo, delayed pod opening and roster accounting.
                        lda     #0                                             ; Report no enemy pixels to draw
                        rtl
fxScatter               lda     >smartAge                                      ; Are we in a large smart bomb explosion?
                        beq     fxTime                                         ; Keep full detail for an ordinary burst
                        lda     >smartStride                                   ; A step of 4 skips every other two-byte word
                        asl     a                                              ; Twice that value
                        clc
                        adc     >smartStride                                   ; Triple the byte step for six-byte records
                        sta     zTemp03                                        ; Skip pieces without shortening the animation
fxTime                  lda     #BURST_TICKS                                   ; Start with the full life of the explosion
                        sec
                        sbc     >sprTimer,x                                    ; Subtract time left to get elapsed updates
                        and     #$FFFE                                         ; Round down to an even byte offset
                        tay                                                    ; Y now selects one of ten times in a drift row
                        phx                                                    ; Keep the actor slot while X indexes the drift
                        clc
                        adc     >burstDX,x                                     ; Add the start of this cloud's X drift row
                        tax
                        lda     >fxDrift,x                                     ; Get the horizontal travel so far
                        clc
                        adc     zTemp00                                        ; Move the whole pattern, including its gaps
                        sta     zTemp00
                        plx                                                    ; Get the actor for the vertical calculation
                        phx                                                    ; Save it again for the return to the caller
                        tya                                                    ; Use the same instant for both axes
                        clc
                        adc     >burstDY,x                                     ; Choose the vertical drift row
                        tax
                        lda     >fxDrift,x                                     ; Get its signed displacement
                        clc
                        adc     zTemp01                                        ; Add that to the original screen row
                        sta     zTemp01
                        tyx                                                    ; Use elapsed time alone for the spread
                        lda     >fxBurst,x                                     ; Look up which outward pose to draw
                        plx                                                    ; Restore the actor offset
fxPhase                 clc                                                    ; Start with the pose offset
                        adc     zTemp02                                        ; Add the base for this kind of actor
                        tay                                                    ; Y points at the even version of this pose
                        lda     zTemp00                                        ; Take the final X position in pixels
                        cmp     #$8000                                         ; Copy the sign into carry before halving
                        ror     a                                              ; Keep negative X negative and save bit 0 in carry
                        sta     zTemp00                                        ; Use the resulting byte column from here on
                        bcc     fxEven                                         ; Even pixels start in the high half of a byte
                        iny
                        iny                                                    ; Odd pixels need the next word in fxStage
fxEven                  phb                                                    ; Save the caller's data bank
                        phk
                        plb                                                    ; Switch to the effects tables
                        lda     fxStage+2,y                                    ; Next entry starts where this list ends
                        sta     zFXEnd                                         ; Stop before reading the next pose
                        lda     fxStage,y                                      ; Fetch the offset of our first input cell
                        tay                                                    ; Y walks the source records
                        phx                                                    ; Keep the slot for storing the bounds later
                        lda     fxStart,x                                      ; Get the first output position for this actor
                        sta     zFXIndex                                       ; Remember where the visible list starts
                        tax                                                    ; X now follows the output instead of the actor
; Compute $2000 + 160 * signed Y + byte X once, even above the HUD.
                        lda     zTemp01                                        ; Start with the possibly negative top row
                        asl     a
                        asl     a                                              ; Multiply by four
                        clc
                        adc     zTemp01                                        ; Add one more copy to make five times Y
                        asl     a
                        asl     a
                        asl     a
                        asl     a
                        asl     a                                              ; Five shifts multiply by 32, giving 160 * Y
                        clc
                        adc     #$2000                                         ; Start of the Super Hi-Res pixels
                        clc
                        adc     zTemp00                                        ; Add our signed horizontal byte position
                        sta     zTemp04                                        ; Base for every piece in this pose
; Clip horizontally before testing the linear address so pixels cannot
; leak into adjacent rows. Keep the addresses in ascending order.
fxLoop                  lda     fxCells+2,y                                    ; Get the byte column relative to the actor
                        clc
                        adc     zTemp00                                        ; Convert to a screen byte column
                        cmp     #160
                        bcs     fxSkip                                         ; Unsigned compare rejects negative columns too
                        lda     fxCells,y                                      ; Read the combined row and column displacement
                        adc     zTemp04                                        ; Carry is already clear from the width test
                        cmp     #$3400                                         ; Row 32 starts at $2000 + 32 * 160
                        bcc     fxSkip                                         ; Protect the scanner and score panels
                        cmp     #$2000+SCREEN_BYTES
                        bcs     fxSkip                                         ; Stop before the scan line control bytes
                        sta     fxNextAddress,x                                ; Save a destination only after both tests
                        lda     fxCells+4,y                                    ; Fetch the mask and colours for this byte
                        sta     fxPacked,x                                     ; Keep them alongside the address
                        inx
                        inx                                                    ; Step past the new output word
fxSkip                  tya                                                    ; Pick up the current source index
                        clc
                        adc     zTemp03                                        ; Advance by one cell or the smart bomb stride
                        tay
                        cpy     zFXEnd                                         ; Still within this pose?
                        bcc     fxLoop
                        cpx     zFXIndex                                       ; Has the output index moved at all?
                        beq     fxEmpty                                        ; Every piece was clipped out
                        stx     zFXEnd                                         ; Save the end before X is used for row lookups

; The converter sorted the pieces from top to bottom. Clipping preserves
; that order. Two lookups give us the extent of the whole effect.
                        lda     fxNextAddress-2,x                              ; Last address actually added to the list
                        jsr     fxScanline                                     ; Find the lowest visible row
                        inc     a                                              ; The beam must pass this row too
                        sta     zTemp05                                        ; Save the first row below the effect
                        ldx     zFXIndex                                       ; Go back to the start of the output
                        lda     fxNextAddress,x                                ; The first surviving byte is at the top
                        jsr     fxScanline
                        plx                                                    ; Restore the actor offset
                        plb                                                    ; Restore the caller's bank
                        sta     >sprTop,x                                      ; Record the top row for the overlap test
                        lda     zFXEnd                                         ; Recover the end of this actor's output
                        sta     >fxNextLimit,x                                 ; The paint pass will stop here
                        lda     zTemp05                                        ; Return the bottom bound to the range builder
                        rtl
fxEmpty                 plx                                                    ; Balance both saves on the empty path
                        plb
                        lda     #0                                             ; Zero tells the caller to check only old pixels
                        rtl

; A table word per 32 bytes of the playfield, starting at $3400.
; Five 32-byte blocks fit exactly in a 160-byte row. Each block has a
; two-byte answer in fxRows, so divide by 16 and drop the low bit. The first
; playfield address $3400 then gives offset $340.
fxScanline              lsr     a                                              ; Start with the full address within bank $01
                        lsr     a
                        lsr     a
                        lsr     a                                              ; Four shifts divide by 16
                        and     #$FFFE                                         ; Round down to the start of a table word
                        tax
                        lda     fxRows-$340,x                                  ; Subtract the table bias as part of the address
                        rts

fxTables                entry                                                  ; Startup address for the boot floppy
                        copy    src/sprites/fragdata.asm                       ; Poses, masks and work lists made by mkfx.py
                        END
