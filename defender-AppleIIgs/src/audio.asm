; Ensoniq DOC playback after Brutal Deluxe's Time Pilot player.
; Stereo swap pairs, no interrupt handler. The first 2048 bytes of
; every effect are already on the chip. Add one 256-byte page to each
; idle buffer per refresh, even during Esc and black screen transitions.
                        copy    src/globals.asm
                        mcopy   src/macros.asm

AUDIO                   START
                        using   VARIABLES

; The IIgs talks to the DOC through four Sound GLU ports. Pick a register
; or a byte of wave RAM with the address ports, then transfer a byte
; through DOCDATA. Keep the system volume in the bottom four bits of every
; control setting.
DOCCTL                  equ     $E0C03C                                        ; Busy flag, access mode and master volume
DOCDATA                 equ     $E0C03D                                        ; Read or write the selected byte
DOCLO                   equ     $E0C03E                                        ; Low address byte or DOC register number
DOCHI                   equ     $E0C03F                                        ; High address byte in wave RAM
SYSVOL                  equ     $E100CA                                        ; System copy of the volume setting
GAIN                    equ     100                                            ; Normal volume of an individual oscillator
; Oscillators n,n+1 right and n+2,n+3 left. Leave the loud last
; oscillator unused. Use the same 9 fractional bits for both sizes.
EFFECT                  equ     0                                              ; Shared voice for most of the game sounds
LASER                   equ     4                                              ; A shot can start over the current effect
SHIP                    equ     8                                              ; The ship and planet can explode together
WORLD                   equ     12                                             ; Each gets its own four oscillators
ENGINE                  equ     16                                             ; Two more, one per side, for continuous thrust
savedCount              ds      1                                              ; Original oscillator count for the trip back
master                  ds      1                                              ; Volume bits to keep when changing modes
engineGain              ds      2                                              ; Zero until we start the engine

; Use the first oscillator number (0, 4, 8 or 12) as a byte offset into all
; these tables. That gives each voice room for a four-byte pointer. A block
; holds 2048 sample bytes, split into eight pages of 256.
streamPtr               ds      16                                             ; Next sample byte to copy from IIgs memory
blocksLeft              ds      16                                             ; Blocks still to put on the chip
nextOsc                 ds      16                                             ; Which partner to fill next, even or odd
pageIndex               ds      16                                             ; Page within the block being filled
docPage                 ds      16                                             ; First page of this block in DOC memory
newStream               ds      16                                             ; Set until the first visit from audioPump
streamLife              ds      16                                             ; Refreshes left before we force a stop
laserCurrent            ds      2                                              ; A later managed effect can cut off the laser

; Set up the chip once before the title. The DOC visits every enabled
; oscillator in turn. Keep the count fixed at 32 so the same frequency
; settings give the same pitch however many sounds we play.
audioInit               entry
                        php                                                    ; Save register sizes and interrupt state
                        sei                                                    ; Keep interrupts out of the port sequence
                        short   m                                              ; The sound ports are one byte wide
                        jsr     docReady                                       ; Wait for the last system access to finish
                        lda     SYSVOL                                         ; Use the player's volume setting
                        and     #15                                            ; Keep just the low four bits
                        sta     master                                         ; Reuse these bits on every change of mode
                        sta     DOCCTL                                         ; Select DOC registers, no address advance
                        lda     #$E1                                           ; Register $E1 controls the oscillator count
                        jsr     docRead                                        ; Read the current setting through the GLU
                        sta     savedCount                                     ; Put it back on exit
                        jsr     haltAll                                        ; Start with all 32 oscillators silent
                        lda     #$E1                                           ; Select the count register again
                        sta     DOCLO
                        lda     #62                                            ; The DOC wants (32 - 1) shifted left once
                        jsr     docWrite                                       ; Write 62 and wait for the chip
                        ldx     #17                                            ; Set up oscillators 17 down through 0

; Each set of 32 registers controls one property. The low five bits select
; the oscillator, so we can OR the group number into its index.
aiSetup                 txa                                                    ; Start with the frequency low byte
                        sta     DOCLO                                          ; Group $00 is just the oscillator number
                        lda     #175                                           ; 8996 Hz at 32 oscillators
                        cpx     #ENGINE                                        ; Is this one of the two engine channels?
                        bcc     aiRate                                         ; No, keep the rate for short effects
                        lda     #80                                            ; 4113 Hz, four-second engine
aiRate                  jsr     docWrite                                       ; Send the low byte
                        txa
                        ora     #$20                                           ; Select the high byte of the frequency
                        sta     DOCLO
                        lda     #0                                             ; Both rates fit in eight bits
                        jsr     docWrite                                       ; Clear the high byte
                        txa
                        ora     #$40                                           ; Select the volume register
                        sta     DOCLO
                        lda     #GAIN                                          ; Start all voices at the same level
                        jsr     docWrite
                        txa
                        ora     #$80                                           ; Wave pointer, in 256-byte pages
                        sta     DOCLO
                        lda     #0                                             ; The engine lives at page 0
                        jsr     docWrite                                       ; Other sounds get a new pointer at play time
                        txa
                        ora     #$C0                                           ; Select wave size and resolution
                        sta     DOCLO
                        lda     #$1B                                           ; Use 2 KiB for an effect
                        cpx     #ENGINE                                        ; The engine has a longer loop
                        bcc     aiSize                                         ; Keep the small size below oscillator 16
                        lda     #$36                                           ; Use all 16 KiB without changing the pitch
aiSize                  jsr     docWrite                                       ; Set this oscillator's size
                        dex
                        bpl     aiSetup                                        ; Repeat through oscillator 0

; $0000-$3FFF looping engine, $4000-$B7FF attacks, $C000-$FFFF
; two 2 KiB buffers per voice. Upload before the first frame.
                        lda     master                                         ; Keep the volume in the low nibble
                        ora     #$60                                           ; Select wave RAM and advance after each byte
                        sta     DOCCTL                                         ; Now a run of stores fills consecutive bytes
                        lda     #0
                        sta     DOCLO                                          ; Start the upload at $0000
                        sta     DOCHI
                        ldx     #SFX_THRUST                                    ; X indexes the table of sample addresses
                        ldy     #16384                                         ; Copy the entire four-second loop
                        jsr     upload                                         ; The DOC address is now $4000
                        ldx     #0                                             ; Start at the first effect
aiClip                  ldy     #2048                                          ; Just the first block of each sound
                        jsr     upload                                         ; It can start playing without a refill
                        inx
                        inx
                        inx
                        inx                                                    ; Each clipPtr entry takes four bytes
                        cpx     #SFX_THRUST                                    ; Have we reached the engine again?
                        bcc     aiClip                                         ; Stop before copying thrust twice
; Use the last free block ($B800) for the second world wave.
; Planet loss can coincide with a ship hit and a managed sound.
                        ldx     #0                                             ; The chip address has advanced to $B800
aiWorld                 lda     >pcmworldexplode+2048,x                        ; Skip the block we just put in the first set
                        sta     DOCDATA                                        ; Write the next sample byte to wave RAM
                        inx
                        cpx     #2048                                          ; One extra block takes the last free 2 KiB
                        bcc     aiWorld                                        ; Leave $C000 onward for the rotating buffers
                        jsr     docReady                                       ; Finish the last write before switching back
                        lda     master
                        sta     DOCCTL                                         ; Return to register access
                        plp                                                    ; Restore the caller's flags and A width
                        longa   on                                             ; Tell Orca/M that A is 16 bits again
                        rts

; upload enters with 8-bit A, X pointing into clipPtr and Y giving the byte
; count. The two scratch words are neighbours on the direct page, so
; [zTemp00] can use the address and bank together.
                        longa   off                                            ; Match the width already selected by audioInit
upload                  sty     zTemp02                                        ; Save the length so Y can count bytes
                        long    m                                              ; Pick up the address a word at a time
                        lda     clipPtr,x                                      ; First word is the offset within the bank
                        sta     zTemp00                                        ; Put it on the direct page
                        lda     clipPtr+2,x                                    ; The bank number follows the address
                        sta     zTemp01                                        ; Keep it beside the low word
                        short   m                                              ; Go back to byte transfers
                        ldy     #0                                             ; Begin at the start of the sample
upByte                  lda     [zTemp00],y                                    ; Follow the full pointer, then add Y
                        sta     DOCDATA                                        ; Only the chip's address advances on this store
                        iny                                                    ; Advance the source to match
                        cpy     zTemp02                                        ; Have we copied the requested byte count?
                        bcc     upByte                                         ; Keep going if there are bytes left
                        rts

; The Sound GLU can still be busy when an accelerated CPU changes
; the address or access mode. Finish each register transaction,
; including the read triggered by fetching the pipelined byte.
docReady                lda     DOCCTL                                         ; Bit 7 says the GLU is still busy
                        bmi     docReady                                       ; A set high bit looks negative to the 65816
                        rts

docRead                 sta     DOCLO                                          ; A names the DOC register to read
                        lda     DOCDATA                                        ; discard previous latch
                        jsr     docReady                                       ; Let the requested byte reach the latch
                        lda     DOCDATA                                        ; Now we get it, starting another read
                        bra     docFinish                                      ; Wait for that one too
docWrite                sta     DOCDATA                                        ; Send A to the register chosen in DOCLO
docFinish               pha                                                    ; Hold the value while docReady borrows A
                        jsr     docReady                                       ; Poll the busy bit after either operation
                        pla                                                    ; Return the byte and set flags from its value
                        rts

; Two passes catch a swap during the first pass.
haltAll                 ldy     #2                                             ; Visit every oscillator twice
haPass                  ldx     #31                                            ; Start with the highest of the 32
haOsc                   txa
                        ora     #$A0                                           ; $A0..$BF are the oscillator controls
                        sta     DOCLO
                        lda     #1                                             ; Set halt and clear the swap mode
                        jsr     docWrite                                       ; Silence this oscillator
                        dex
                        bpl     haOsc                                          ; Work down to oscillator 0
                        dey                                                    ; One sweep complete
                        bne     haPass                                         ; Catch any partner that restarted behind us
                        rts
                        longa   on

; Silence the chip before returning to GS/OS. Leaving all 32 enabled would
; change the rate of sounds played by the next program.
audioExit               entry
                        php                                                    ; Save the caller's interrupt setting
                        sei                                                    ; Keep the register writes together
                        short   m                                              ; Use byte stores for the sound ports
                        lda     master
                        sta     DOCCTL                                         ; Select registers with the saved volume
                        jsr     haltAll                                        ; Stop even a loop still running on exit
                        lda     #$E1                                           ; Select the count register
                        sta     DOCLO
                        lda     savedCount                                     ; Recover the system's original setting
                        jsr     docWrite                                       ; Restore it before enabling interrupts
                        plp                                                    ; Restore the former flags and widths
                        longa   on
                        rts

; Managed effects replace each other. WCPlayer starts the laser
; without cutting the previous sound, then gives it to the manager.
playEffect              entry
                        phx                                                    ; The caller can be walking the actor arrays
                        phy                                                    ; Keep both index registers intact
                        pha                                                    ; Save the requested clip offset
                        lda     laserCurrent                                   ; Did we give the laser to the manager?
                        beq     peReady                                        ; No laser to silence this time
                        stz     laserCurrent                                   ; Release it before starting the next sound
                        ldx     #LASER                                         ; Select the laser's own set of four
                        jsr     stopStream                                     ; Cancel both channels and any refills
peReady                 pla                                                    ; Get back the requested clip
                        ldx     #EFFECT                                        ; Use the shared effect voice
                        bra     play                                           ; All four entry points start sounds here
playLaser               entry
                        phx                                                    ; Save the caller's X and Y
                        phy
                        lda     #1                                             ; Mark this shot as replaceable
                        sta     laserCurrent
                        lda     #SFX_LASER                                     ; Pick the laser sample
                        ldx     #LASER                                         ; Reusing this voice cuts off an older shot
                        bra     play                                           ; Leave the managed effect playing
playDeath               entry
                        phx
                        phy
                        lda     #SFX_PLAYERDIE                                 ; Hull explosion sample
                        ldx     #SHIP                                          ; Use its independent stereo voice
                        bra     play
playWorld               entry
                        phx
                        phy
                        lda     #SFX_WORLD                                     ; Planet explosion sample
                        ldx     #WORLD                                         ; Fall through with its own voice selected

; A selects a clip and X selects a voice. Both are byte offsets, so we can
; change which sample plays without moving any of the tables. The sample
; packer keeps each clip in one bank.
play                    tay                                                    ; Y indexes the clip tables throughout setup
                        jsr     stopStream                                     ; Retire the old sound on this voice only
                        lda     clipPtr,y                                      ; Start from the sample's address
                        clc
                        adc     #2048                                          ; Skip the first block, already in wave RAM
                        sta     streamPtr,x                                    ; Next refill starts at block two
                        lda     clipPtr+2,y                                    ; Fetch the bank containing the entire clip
                        sta     streamPtr+2,x                                  ; Keep it fixed as we advance the low word
; Always finish on the odd oscillator. An even one-shot would
; retrigger with its partner still in swap mode.
                        lda     clipBlocks,y                                   ; How many blocks will the voice play?
; The DOC should halt itself. Keep a deadline even after the last
; refill in case a swap leaves either channel playing. Allow 14
; refreshes per 2048-byte block (13.66 at 60 Hz), plus the trigger.
                        asl     a                                              ; Twice the number of blocks
                        sta     streamLife,x                                   ; Keep 2 times the count for subtraction
                        asl     a                                              ; Multiply by another eight
                        asl     a
                        asl     a                                              ; A now holds 16 times the count
                        sec
                        sbc     streamLife,x                                   ; 16 minus 2 gives 14 refreshes per block
                        inc     a                                              ; Include the refresh that starts the sound
                        sta     streamLife,x                                   ; Keep counting after the last copy finishes
                        lda     clipBlocks,y                                   ; Return to the actual block count
                        dec     a                                              ; Take off the block already on the chip
                        sta     blocksLeft,x                                   ; Only these blocks still need attention
                        and     #1                                             ; Keep the low bit to choose a partner
                        sta     nextOsc,x                                      ; Two blocks need odd next, three need even
                        stz     pageIndex,x                                    ; Begin at the first page of a fresh block
                        inc     newStream,x                                    ; Defer copying until after the trigger frame
                        tya                                                    ; The clip offset advances by four per sound
                        asl     a                                              ; Double it for eight DOC pages per sound
                        clc
                        adc     #$40                                           ; The first blocks begin at page $40
                        sta     docPage,x                                      ; Point at this clip's opening block
                        lda     #2                                             ; Control 2 starts a one-shot immediately
                        ldy     blocksLeft,x                                   ; Is there more than this one block?
                        beq     plOne                                          ; No, the DOC can stop at the end
                        lda     #6                                             ; Control 6 starts now and swaps at the end
plOne                   pha                                                    ; Save the control while we pick oscillators
                        txa                                                    ; Start at the right channel's even member
                        ora     nextOsc,x                                      ; Select the one due for the next refill
                        eor     #1                                             ; Start its partner so the last one is odd
                        tay                                                    ; Y now names the first right oscillator
                        pla                                                    ; Recover the start command
                        jsr     setPair                                        ; Set the wave pointers and start both sides
                        ply                                                    ; Restore the caller's Y and X
                        plx
                        rts

stopStream              stz     blocksLeft,x                                   ; Cancel any outstanding sample transfers
                        stz     newStream,x                                    ; Forget a start that has yet to be serviced
                        stz     streamLife,x                                   ; Remove the deadline as well
                        phy                                                    ; play keeps its clip offset in Y
                        php                                                    ; Save the current processor flags
                        sei                                                    ; Keep the four control writes together
                        short   m                                              ; Switch to byte transfers
                        lda     master
                        sta     DOCCTL                                         ; Choose the DOC register file
; An odd oscillator can swap back to the even one between the two
; writes. As in haltAll, disarm swap on both, then halt both again.
                        ldy     #2                                             ; Run two passes over just this voice
ssPass                  txa                                                    ; X is the even oscillator on the right
                        ora     #$A0                                           ; Select its control register
                        sta     DOCLO
                        lda     #1                                             ; Halt it and remove swap mode
                        jsr     docWrite
                        txa
                        ora     #$A1                                           ; Next is its odd partner on the right
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        txa
                        ora     #$A2                                           ; The left pair starts two oscillators later
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        txa
                        ora     #$A3                                           ; Finish with the odd member on the left
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite
                        dey                                                    ; One sweep complete
                        bne     ssPass                                         ; Repeat with swapping disabled
                        plp                                                    ; Restore flags, including register widths
                        longa   on
                        ply                                                    ; Return the clip index intact
                        rts

; Y is the right oscillator, A the control byte. Arm a halted
; partner with 7 (swap) or 3 (one-shot) before the handoff.
setPair                 php                                                    ; Save the current width and interrupt state
                        sei                                                    ; Change both channels in one short sequence
                        short   m                                              ; Control and page numbers are bytes
                        pha                                                    ; Keep the requested control on the stack
                        tya                                                    ; Y is the right oscillator
                        ora     #$80                                           ; Choose its wave pointer
                        sta     DOCLO
                        lda     docPage,x                                      ; The page holds the high byte of the address
                        jsr     docWrite                                       ; Set where playback begins on the right
                        tya
                        ora     #$82                                           ; Add two for the matching left oscillator
                        sta     DOCLO
                        lda     docPage,x                                      ; Use the very same samples on both sides
                        jsr     docWrite                                       ; Set the left pointer before either starts
                        tya
                        ora     #$A0                                           ; Select the right control register
                        sta     DOCLO
                        pla                                                    ; Recover the requested mode
                        jsr     docWrite                                       ; Right uses output 0
                        pha                                                    ; Keep a copy while selecting the left side
                        tya
                        ora     #$A2                                           ; Left control is two registers farther on
                        sta     DOCLO
                        pla                                                    ; Start with the same playback mode
                        ora     #$10                                           ; Select the other output for the left ear
                        jsr     docWrite                                       ; Write the matching command
                        plp                                                    ; Restore the caller's processor flags
                        longa   on
                        rts

; The frame clock also runs with the front-end art bank selected.
audioPump               entry
                        phb                                                    ; Save the caller's data bank
                        phk                                                    ; Push the bank this code lives in
                        plb                                                    ; Use it to reach the sound tables
                        phx                                                    ; Keep the caller's loop counters
                        phy
                        ldx     #WORLD                                         ; Visit WORLD, SHIP, LASER and EFFECT in turn
apStream                lda     streamLife,x                                   ; How much time does this clip have left?
                        beq     apNext                                         ; Zero means we have nothing to service
                        dec     streamLife,x                                   ; Charge one refresh even on the last block
                        bne     apCheck                                        ; Still within the playback time?
                        jsr     stopStream                                     ; Time is up, silence both pairs
                        bra     apNext                                         ; Continue with the next voice
apCheck                 lda     blocksLeft,x                                   ; Are there more blocks to queue?
                        beq     apNext                                         ; The last one can play out on its own
; A wave lasts 13.6 refreshes. Let its trigger frame finish before
; starting the eight transfers. A superseded cue costs no copies.
                        lda     newStream,x                                    ; Is this the first visit since play?
                        beq     apFill                                         ; No, continue the normal refill
                        stz     newStream,x                                    ; The next visit may start copying
                        cpx     #WORLD                                         ; The planet has an extra block on the chip
                        bne     apNext                                         ; Other voices can wait until next refresh
                        lda     #$B8                                           ; Use the block saved at $B800 during startup
                        sta     docPage,x                                      ; No sample transfer needed this time
                        txa                                                    ; Combine the voice base with its partner bit
                        ora     nextOsc,x
                        tay                                                    ; Y selects the waiting right oscillator
                        lda     #7                                             ; Set swap mode with the halt bit still set
                        jsr     setPair                                        ; The playing pair will start this pair
                        lda     streamPtr,x                                    ; Step past that preloaded block in IIgs RAM
                        clc
                        adc     #2048                                          ; It accounts for another 2 KiB
                        sta     streamPtr,x
                        jsr     nextBlock                                      ; Mark the other pair as next to fill
                        bra     apNext                                         ; One block queued, leave it there
apFill                  jsr     refill                                         ; Try one 256-byte transfer on this voice
apNext                  dex
                        dex
                        dex
                        dex                                                    ; Back up four to the previous voice
                        bpl     apStream                                       ; Include the effect voice at offset zero
                        ply                                                    ; Return the loop counters
                        plx
                        plb                                                    ; Restore the bank the caller was using
                        rts

; Only the first page of a block needs a check for free oscillators.
; Playing 2048 samples takes nearly 14 refreshes. We can put the next block
; in place in eight, one 256-byte page per refresh.
refill                  php                                                    ; Save the current interrupt setting
                        sei                                                    ; Keep the DOC address stable for this page
                        short   m                                              ; Set up the byte-wide ports
                        lda     master
                        sta     DOCCTL                                         ; Select registers to check the halt bits
                        lda     pageIndex,x                                    ; Where are we within this block?
                        bne     rfCopy                                         ; Already started, continue the copy
; Both sides must have finished before reusing the shared buffer.
                        txa                                                    ; Start with the right side of the voice
                        ora     nextOsc,x                                      ; Choose the partner we want to reuse
                        ora     #$A0                                           ; Look at its control register
                        jsr     docRead                                        ; Get the current playback mode
                        lsr     a                                              ; Bit 0 is the halt bit, now in carry
                        bcc     rfBusy                                         ; Still playing on the right, try next time
                        txa
                        ora     nextOsc,x                                      ; Choose the same partner on the left
                        ora     #$A2                                           ; Its control register is two bytes higher
                        jsr     docRead
                        lsr     a                                              ; Move the left halt bit into carry
                        bcs     rfIdle                                         ; Both sides have stopped reading the buffer
rfBusy                  plp                                                    ; Leave the block and page counters untouched
                        rts

; Four voices have two buffers each. Number them 0..7, then allow eight
; pages per buffer starting at $C000. For example LASER has X = 4 and gets
; buffers 2 and 3, at $D000 and $D800.
rfIdle                  txa                                                    ; X steps by four between voices
                        lsr     a                                              ; Now the bases are 0, 2, 4 and 6
                        ora     nextOsc,x                                      ; Select one of the two buffers
                        asl     a                                              ; Multiply the buffer number by eight
                        asl     a
                        asl     a
                        ora     #$C0                                           ; Add the starting page of the buffer area
                        sta     docPage,x                                      ; Keep this page for the whole block
                        long    m                                              ; Use whole words for the stream counters
                        txa                                                    ; Return to oscillator numbering
                        ora     nextOsc,x                                      ; Pick the idle partner again
                        tay
                        lda     blocksLeft,x                                   ; Count this block among the ones left
                        cmp     #1                                             ; Will it be the last?
                        beq     rfFinal                                        ; Yes, stop at its end
                        lda     #7                                             ; Otherwise wait for a swap and pass it on
                        bra     rfArm
rfFinal                 lda     #3                                             ; Halted one-shot, ready to play once
rfArm                   jsr     setPair                                        ; Set both pointers and controls together
                        short   m                                              ; Transfer sample data a byte at a time
rfCopy                  lda     master                                         ; Keep the system volume
                        ora     #$60                                           ; Enable RAM and automatic address advance
                        sta     DOCCTL
                        lda     #0                                             ; Begin at byte zero of the page
                        sta     DOCLO
                        lda     docPage,x                                      ; Start with the first page of the buffer
                        clc
                        adc     pageIndex,x                                    ; Add the number of pages already copied
                        sta     DOCHI                                          ; Select the page we will fill this refresh
                        ldy     streamPtr,x                                    ; Y holds the address within the sample bank
                        lda     streamPtr+2,x                                  ; Get the bank containing the sample
                        pha                                                    ; Pass this byte through the stack
                        plb                                                    ; Make it the data bank for the copy
; The same unrolled page transfer as Time Pilot. DBR is the sample
; bank. Use long stores so the game's direct page remains intact.
                        lcla    &n                                             ; Orca/M counts bytes at assembly time
&n                      seta    0                                              ; First displacement from Y is zero
.PAGE
                        lda     |&n,y                                          ; Read one byte from the selected sample bank
                        sta     DOCDATA                                        ; Store to the fixed sound port in bank $E0
                        actr    100                                            ; Allow more assembly-time branches
&n                      seta    &n+1                                           ; Advance the displacement in the next LDA
                        aif     &n<256,^PAGE                                   ; Emit 256 pairs with no loop at run time
                        phk                                                    ; Get back to the bank containing this code
                        plb
                        jsr     docReady                                       ; Wait for the final sample write to finish
                        lda     master
                        sta     DOCCTL                                         ; Turn off RAM access and automatic advance
                        long    m                                              ; Work with full addresses again
                        lda     streamPtr,x                                    ; Find the source of the next page
                        clc
                        adc     #256                                           ; We just transferred 256 bytes
                        sta     streamPtr,x
                        inc     pageIndex,x                                    ; Count this page on the DOC side as well
                        lda     pageIndex,x
                        cmp     #8                                             ; Have we filled the whole 2 KiB buffer?
                        bcc     rfReturn                                       ; No, leave the rest for the next refresh
                        stz     pageIndex,x                                    ; The next block starts at its first page
                        jsr     nextBlock                                      ; Switch buffers and count off this block
rfReturn                plp                                                    ; Restore the caller's interrupt state
                        rts

nextBlock               lda     nextOsc,x                                      ; Which partner did we just queue?
                        eor     #1                                             ; Flip between even and odd
                        sta     nextOsc,x                                      ; Next time we fill the other buffer
                        dec     blocksLeft,x                                   ; One fewer block needs a transfer
                        rts

; Start only on the first O press. Coasting changes gain in place.
engineStep              entry
                        lda     zThrust                                        ; Is the player holding thrust?
                        bne     enFull                                         ; Yes, bring the engine up to full volume
                        lda     engineGain                                     ; Have we started the loop yet?
                        beq     enDone                                         ; Leave the ship silent until the first press
                        lda     #GAIN/10                                       ; Coast at one tenth of normal gain
                        bra     enChange                                       ; Keep playing from the current sample
enFull                  lda     #GAIN                                          ; Use full gain while thrusting
                        bra     enChange
engineOff               entry
                        lda     #0                                             ; Request silence after a hit or wave clear
enChange                cmp     engineGain                                     ; Compare with the last gain sent to the DOC
                        beq     enDone                                         ; Avoid writing both registers every frame
                        php                                                    ; Remember flags and register widths
                        sei                                                    ; Keep the two sides together
                        ldx     engineGain                                     ; Hold on to the old gain
                        sta     engineGain                                     ; Remember the new one for the next update
                        short   m                                              ; Switch to one-byte writes
                        lda     master
                        sta     DOCCTL                                         ; Select registers at the system volume
                        lda     #$40+ENGINE                                    ; Set the right engine oscillator's volume
                        sta     DOCLO
                        lda     engineGain                                     ; Read the low byte of the new gain
                        jsr     docWrite                                       ; docWrite returns the byte it sent
                        lda     #$41+ENGINE                                    ; The next oscillator is the left side
                        sta     DOCLO
                        lda     engineGain
                        jsr     docWrite                                       ; Give both the same gain
                        beq     enStop                                         ; Zero gain means stop the loop
                        cpx     #0                                             ; Was it silent before this change?
                        bne     enReturn                                       ; Already running, leave the loop in phase
                        lda     #$A0+ENGINE                                    ; Choose the right engine control
                        sta     DOCLO
                        lda     #0                                             ; Free run, output 0
                        jsr     docWrite                                       ; Start at the engine wave set up by audioInit
                        lda     #$A1+ENGINE                                    ; Now choose the left control
                        sta     DOCLO
                        lda     #$10                                           ; Free run, output 1
                        jsr     docWrite                                       ; Start the matching loop
                        bra     enReturn
enStop                  lda     #$A0+ENGINE                                    ; Select the first engine oscillator
                        sta     DOCLO
                        lda     #1                                             ; Set the halt bit
                        jsr     docWrite                                       ; Stop the right side
                        lda     #$A1+ENGINE                                    ; Select the second engine oscillator
                        sta     DOCLO
                        lda     #1
                        jsr     docWrite                                       ; Stop the left side
enReturn                plp                                                    ; Restore flags including A width
                        longa   on
enDone                  rts

matchSound              entry
; A fresh match owns the whole DOC. Do not rely on the previous
; match's engine gain or laser flag to identify running oscillators.
                        php                                                    ; Save the interrupt and register settings
                        sei                                                    ; Take control of the sound ports
                        short   m                                              ; Use the byte-wide registers
                        lda     master
                        sta     DOCCTL                                         ; Keep the system volume
                        jsr     haltAll                                        ; Even a title sound can still be playing
                        plp                                                    ; Restore normal interrupt handling
                        longa   on
                        stz     engineGain                                     ; First thrust can start a fresh loop
                        stz     laserCurrent                                   ; No shot belongs to this match yet
                        ldx     #WORLD                                         ; Start with the last of the four voices
msClear                 stz     streamLife,x                                   ; Cancel any forced stop
                        stz     blocksLeft,x                                   ; Cancel any partly loaded block
                        stz     newStream,x                                    ; Forget pending starts
                        dex
                        dex
                        dex
                        dex                                                    ; Back up by one four-byte slot
                        bpl     msClear                                        ; Repeat down through EFFECT
                        lda     #SFX_START                                     ; Use the match start sample
                        jmp     playEffect                                     ; Return through the managed effect player

; WCMainLoop resolves catches after the AI and laser hits last.
; Keep the last call in each pass, not a backlog of stale events.

; The high byte tells us when Cocoa would have made the call. The low byte
; picks the sample. Compare with $FF in the low byte so a second call in
; the same pass always wins, whatever its sample number.
pendingCue              ds      2                                              ; One request to consider at the end of combat
queueCue                entry
                        pha                                                    ; Save the actual pass and clip
                        and     #$FF00                                         ; Keep the pass, throw away the clip for now
                        ora     #$FF                                           ; Make this the largest value in that pass
                        cmp     pendingCue                                     ; Does a later pass already have the slot?
                        pla                                                    ; Recover the request, leaving carry alone
                        bcc     qcDone                                         ; Yes, leave the later call in place
                        sta     pendingCue                                     ; Replace an earlier call or one from this pass
qcDone                  rts

playCue                 entry
                        lda     pendingCue                                     ; Combat has finished choosing the sound
                        beq     qcDone                                         ; No request this update
                        stz     pendingCue                                     ; Consume it exactly once
                        and     #255                                           ; Only the sample offset goes to playEffect
                        jmp     playEffect                                     ; Let the managed voice take it from here

; Scheduled landers, mutants, pods and returning swarmers only.
; One visible centre anywhere in the group triggers inbound.
entrySound              entry
                        lda     #3                                             ; Centre a seven-pixel sprite
                        cpx     #SWARM_START                                   ; Is this one of the returning swarmers?
                        bcc     esWrap                                         ; For wider sprites keep the offset of three
                        dec     a                                              ; A five-pixel swarmer needs only two
esWrap                  clc
                        adc     sprX,x                                         ; Add the centre offset to its world X
                        sec
                        sbc     zCamX                                          ; Measure from the left edge of the view
                        bpl     esRight                                        ; Already on or to the right of that edge?
                        clc
                        adc     #WORLD_W                                       ; Look across the seam for a negative offset
esRight                 cmp     #WORLD_W                                       ; Adding the centre can cross the far end
                        bcc     esView                                         ; Inside the world already?
                        sbc     #WORLD_W                                       ; Wrap that centre back to the start
esView                  cmp     #SCREENW                                       ; Is it within the 320 visible pixels?
                        bcs     qcDone                                         ; Offscreen arrivals stay silent
                        lda     #CUE_ENTRY+SFX_INBOUND                         ; Queue a single arrival sound for this pass
                        bra     queueCue                                       ; Other arrivals replace it with the same cue

; Check laser targets before clearing the carrier and its cargo.
; A smart bomb owns its one sound even if a laser also connects.
hitSound                entry
                        lda     smartActive                                    ; Is this kill part of a smart bomb sweep?
                        bne     qcDone                                         ; Let the bomb play its own sound
                        lda     #CUE_HIT+SFX_LANDERDIE                         ; Assume the usual hit sound
                        cpx     #POD_START                                     ; Pods, swarmers and baiters come last
                        bcs     queueCue                                       ; They all use this sound
                        cpx     #BOMBER_START                                  ; Next down are the bombers
                        bcs     hsBomber                                       ; Give them a separate explosion
                        cpx     #HUMAN_START                                   ; Are we in the human slots?
                        bcs     queueCue                                       ; Use the usual sound for a human too
                        ldy     landState,x                                    ; Only a lander might be carrying someone
                        cpy     #HOIST                                         ; Has it begun to lift the human?
                        bne     queueCue                                       ; No, use the regular hit
                        lda     #CUE_HIT+SFX_FALL                              ; The human will fall when the carrier dies
                        bra     queueCue                                       ; Queue the release sound instead
hsBomber                lda     #CUE_HIT+SFX_BOMBERDIE                         ; Use the bomber's own sample
                        bra     queueCue                                       ; Give it the same hit priority
                        END
