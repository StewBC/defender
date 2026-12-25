; Compare the same manual keyboard reader with service requests off and on.
; Defender supplies the takeover, the interrupt callback and the handoff.
; Here we log both bytes instead of turning the keys into game controls.
                        mcopy   src/macros.asm

ADBTEST                 START
                        phb                                                    ; Save the data bank we inherited from GS/OS
                        phk                                                    ; Get the bank containing this program
                        plb                                                    ; Use it for the variables beside our code
                        long    m,i                                            ; Set A, X and Y to 16 bits
                        ~TLStartUp                                             ; Start the IIgs Tool Locator
                        jsr     display                                        ; Set up a 40-column text page for the log

                        jsr     keyboardInit                                   ; Save the mode and silence keyboard SRQs
                        bcc     started                                        ; Defender checked both settings for us
                        cmp     #0                                             ; A successful rollback can leave zero in A
                        bne     failed                                         ; Keep a more specific error if available
                        lda     #$F009                                         ; Startup failed before we could start polling
                        bra     failed
started                 jsr     showSRQ                                        ; Use the reply from the actual keyboard
                        bra     run

; Restore from the same starting point as Defender, even if we quit with
; SRQ on. A keyboard that was already quiet needs to stay quiet on exit.
; A failed switch leaves the actual bit uncertain, so try OFF then too.
switchFailed            sta     error                                          ; Keep the cause even if the handoff works
                        bra     quiet
restore                 lda     register3                                      ; Last verified device setting
                        bit     #$2000                                         ; Have we enabled service requests?
                        beq     handoff                                        ; Already in the state Defender expects
quiet                   lda     #0                                             ; Ask for a clear SRQ bit
                        jsr     changeSRQ                                      ; Return to normal manual polling first
                        bcc     handoff
                        sta     error                                          ; Still let the game restore automatic polling
handoff                 jsr     keyboardExit                                   ; Drain callbacks and return control to GS/OS
                        bcs     failed                                         ; The handoff itself failed
                        jsr     showSRQ                                        ; Show the final register 3 reply
                        lda     error                                          ; Did a poll or switch fail earlier?
                        beq     finish                                         ; Leave the last event visible briefly
failed                  sta     error                                          ; Keep the error on screen for inspection
                        jsr     stats
                        ldx     #600                                           ; About ten seconds at 60 Hz
                        bra     hold
finish                  jsr     stats                                          ; Include the reply containing Return
                        ldx     #7                                             ; Eight characters in RESTORED
                        short   m
showRestored            lda     restored,x                                     ; Read one letter of the handoff message
                        ora     #$80                                           ; Show it in normal video
                        sta     >$E00752,x                                     ; Row 22 just above the quit instructions
                        dex
                        bpl     showRestored                                   ; Finish with the first letter
                        long    m
                        ldx     #30                                            ; About half a second at 60 Hz
hold                    jsr     vbl                                            ; Wait one display refresh
                        dex
                        bne     hold
exit                    jsr     screenOff                                      ; Restore the saved video settings
                        ~TLShutDown                                            ; Balance the startup call
                        plb                                                    ; Return to the data bank we inherited
                        _quitgs quitParms                                      ; Quit through GS/OS
quitParms               dc      h'00000000'

; Only one TALK can be outstanding. The interrupt routine in keyboard.asm
; clears its busy byte last. Until then even the first event may be stale.
run                     jsr     vbl                                            ; Start on the next vertical blank
                        inc     frames                                         ; Count passes, including waits for a reply
                        jsr     stats                                          ; Update the counters on the text screen
                        lda     adbPending                                     ; The callback owns the packet while busy
                        and     #255                                           ; Ignore the neighbouring byte
                        beq     ready                                          ; It is safe to look at the reply now
                        lda     waiting                                        ; Count frames with an outstanding request
                        cmp     #$FF                                           ; Leave a long wait visible at FF
                        beq     run
                        inc     waiting                                        ; One more refresh without a reply
                        bra     run
ready                   stz     waiting                                        ; The callback has finished, if we sent a TALK
                        lda     submitted                                      ; Skip the first pass and rejected requests
                        bne     received                                       ; Process this reply before sending another
                        jmp     submit                                         ; There is no reply to count
received                stz     submitted                                      ; Count this completion exactly once
                        inc     replies                                        ; Empty packets also tell us the bus is alive
                        inc     idle                                           ; A real event will restart the timeout
                        jsr     rate                                           ; How many replies fit into a clock second?
                        short   m                                              ; The shared flags are single bytes
                        lda     adbHasData                                     ; Did the keyboard return any events?
                        beq     consumed                                       ; An empty reply leaves the old bytes in place
                        stz     adbHasData                                     ; Mark the pair as consumed
                        long    m                                              ; Use a word for the log and its counters
; The two keyboard bytes are returned as a word, high byte first on ADB.
                        lda     adbPacket+1                                    ; Read the older event first
                        and     #$FF                                           ; Isolate just that byte
                        jsr     event                                          ; Log it unless it is filler
                        lda     adbPacket                                      ; Now pick up the second event
                        and     #$FF                                           ; Drop the high byte we already handled
                        jsr     event                                          ; A quick tap can release the same key here
consumed                long    m                                              ; Empty replies arrive here with A still short
                        lda     register3                                      ; Can the system also receive keyboard events?
                        bit     #$2000
                        beq     commands                                       ; OFF uses only the game's raw ADB reader
                        jsr     systemKey                                      ; Check the classic keyboard latch as well
; When the system sees the press, give it time to see the release too.
; Taking the release away can leave the system repeating S into Finder.
commands                lda     grace                                          ; Did we just receive an ASCII command?
                        beq     decide                                         ; Raw key pairs need no delay
                        dec     grace                                          ; One less refresh before the switch
                        jsr     vbl                                            ; Let the system handle the key release
                        jsr     systemKey                                      ; A repeat extends the wait
                        bra     commands                                       ; Hold off on TALK until the key is quiet
decide                  lda     quitFlag                                       ; Return takes precedence over a change of mode
                        bne     leave                                          ; Both event slots have been processed
                        lda     idle                                           ; Count completed polls since the last key
                        cmp     #7200                                          ; Two minutes at 60 polls a second
                        bcc     checkSwitch
leave                   jmp     restore                                        ; No callback is outstanding at this point
; With SRQ enabled a system handler can get to a key before our TALK.
; If even the S release goes missing, waiting quietly gets control back.
checkSwitch             lda     toggle                                         ; Was S released in either slot?
                        bne     flipSRQ                                        ; A deliberate change always takes priority
                        lda     idle                                           ; How long since we saw a key ourselves?
                        cmp     #600                                           ; About ten seconds of completed polls
                        bcc     submit                                         ; Give the operator time to compare the modes
                        lda     register3                                      ; Only ON needs this escape route
                        bit     #$2000                                         ; Are keyboard requests still enabled?
                        beq     submit                                         ; Keep the normal setting until the idle exit
flipSRQ                 stz     toggle                                         ; Consume the request before switching
                        lda     register3                                      ; Use the last reading as our starting point
                        eor     #$2000                                         ; Flip the service request bit
                        and     #$2000                                         ; Pass only that bit to changeSRQ
                        jsr     changeSRQ                                      ; No register 0 TALK can overlap this change
                        bcc     switched
                        jmp     switchFailed                                   ; Do not label an unverified setting as active
switched                jsr     showSRQ                                        ; Show what the keyboard reported
                        stz     timed                                          ; Discard the second split between modes

; Issue the same TALK as readKeys. Keep the Toolbox result here so even
; a busy bus is visible. An accepted request may finish before
; the dispatcher returns, which is why we mark it busy before the call.
submit                  short   m                                              ; Set just the busy byte
                        inc     adbPending                                     ; Give the interrupt routine the packet
                        long    m                                              ; Push word arguments for the Toolbox
                        pea     adbComplete|-16                                ; Bank of Defender's completion routine
                        pea     adbComplete                                    ; Address within that bank
                        lda     adbTalk                                        ; TALK register 0 at the configured address
                        pha
                        ldx     #$0D09                                         ; AsyncADBReceive
                        jsl     $E10000                                        ; The Toolbox calls adbComplete with the reply
                        bcs     rejected                                       ; No callback will follow a rejected command
                        inc     submitted                                      ; Expect a completion, even if it has no data
                        jmp     run
rejected                cmp     #$0982                                         ; Busy means we can simply try again
                        bne     pollError                                      ; Keep other failures in the error field
                        inc     busy                                           ; Show how often we lost a turn on the bus
                        bra     retry
pollError               sta     error                                          ; Save the full Toolbox error
retry                   short   m                                              ; Only one byte belongs to the pending flag
                        stz     adbPending                                     ; Return the packet to the main loop ourselves
                        long    m
                        jmp     run                                            ; Try again on the next refresh

; With a keyboard handler already installed, the system can collect a
; key before our next TALK. ROM 01 supplies a character at $C000 in that
; case. Show it separately because it tells us nothing about key releases.
systemKey               short   m                                              ; The classic keyboard latch holds one byte
                        lda     >$E0C000                                       ; Bit 7 means a new character is waiting
                        bpl     noChar                                         ; Leave an empty latch alone
                        and     #$7F                                           ; Strip the strobe to get the ASCII code
                        sta     systemChar                                     ; Keep it while we acknowledge the key
                        lda     >$E0C010                                       ; Clear the strobe once for this character
                        long    m
                        stz     idle                                           ; This counts as activity for both timeouts
                        ldx     #$050+13                                       ; Use a separate field below the raw log
                        lda     systemChar                                     ; The high byte stays zero
                        jsr     byte                                           ; Show the actual ASCII code in hex
                        cmp     #$0D                                           ; Return through the system keyboard
                        bne     testS
                        inc     quitFlag                                       ; The latch gives us no release to wait for
                        bra     allowUp
testS                   ora     #$20                                           ; Make uppercase S compare like lowercase s
                        cmp     #$73                                           ; Only S changes the device setting
                        bne     sysDone
                        inc     toggle                                         ; Take the usual checked path back to OFF
                        stz     sDown                                          ; Ignore a lone raw release after the change
allowUp                 lda     #50                                            ; Allow a normal tap and the first repeat
                        sta     grace                                          ; Each repeat extends the wait for release
sysDone                 rts
noChar                  long    m                                              ; Return with the word size the loop expects
                        rts

; Register 3 bit 13 controls whether this keyboard can ask for service.
; The controller stays in manual mode throughout. When enabling requests,
; use Defender's temporary handler only if GS/OS has none for this device.
changeSRQ               sta     wanted                                         ; Zero for OFF, $2000 for ON
                        bit     #$2000                                         ; Test A regardless of the caller's flags
                        beq     disable                                        ; Only enabling needs an SRQ handler
                        jsr     ensureOwner                                    ; Reuse the system handler when available
                        bcs     changeDone                                     ; Do not enable without a registered handler
                        short   m                                              ; A latched key from before ON is not a command
                        lda     >$E0C010                                       ; Clear the old keyboard strobe
                        long    m
                        lda     #$50                                           ; Enable keyboard service requests
                        bra     sendChange
disable                 lda     #$70                                           ; Silence just this keyboard
sendChange              jsr     keyboardSRQ                                    ; Defender adds the device address
                        php                                                    ; Keep carry while the controller settles
                        pha                                                    ; Keep the Toolbox result with it
                        jsr     settleADB                                      ; Give the device two display refreshes
                        jsr     releaseOwner                                   ; Remove only a registration we added
                        pla                                                    ; Recover the result of the command
                        plp                                                    ; Restore its carry flag
                        bcs     changeDone                                     ; An error leaves the actual state uncertain
                        jsr     readReg3                                       ; TALK to the device to check the result
                        bcs     changeDone
                        lda     register3                                      ; The callback leaves FFFF for an empty reply
                        cmp     #$FFFF
                        beq     noDevice                                       ; Do not mistake that for SRQ enabled
                        eor     savedReg                                       ; Compare with the keyboard we took over
                        and     #255                                           ; Only the low byte identifies the handler
                        bne     wrongHandler                                   ; The address bits above it can vary
                        lda     register3                                      ; Use the fresh reading for the SRQ check
                        eor     wanted                                         ; A set bit now means a difference
                        bit     #$2000                                         ; Ignore every other register bit
                        bne     wrongSRQ
                        clc                                                    ; The keyboard confirmed the switch
changeDone              rts
noDevice                lda     #$F004                                         ; Same empty reply code as Defender
                        bra     changeError
wrongHandler            lda     #$F006                                         ; The handler ID changed
                        bra     changeError
wrongSRQ                lda     #$F003                                         ; The requested SRQ bit did not take
changeError             sec                                                    ; Tell the caller to restore and stop
                        rts

; The game measures a wrap at the bottom of the HUD. Our text screen has
; no HUD, so use the hardware counter directly. The shared wait routine
; only tests whether the new reading is lower than the previous one.
screenRaster            entry
                        lda     >$E0C02E                                       ; Read the upper eight bits of the scan line
                        and     #255                                           ; Drop the adjacent switch
                        rts

; Report the actual device replies. OFF and ON come from the same bit
; that the game checks before letting the player fly.
showSRQ                 ldx     #$080+25                                       ; Original register 3 value
                        lda     savedReg
                        jsr     hex
                        ldx     #$080+35                                       ; Most recent verified value
                        lda     register3
                        jsr     hex                                            ; A still holds the register after printing
                        ldy     #0                                             ; The first three letters spell OFF
                        bit     #$2000                                         ; Does the device have permission to signal?
                        beq     srqText
                        ldy     #3                                             ; Use ON followed by a space to erase the F
srqText                 ldx     #0                                             ; Start at the first letter of the setting
                        short   m
srqLetter               lda     settings,y                                     ; Pick one letter at a time
                        ora     #$80                                           ; Select normal video
                        sta     >$E00486,x                                     ; Row 1, column 6
                        iny
                        inx
                        cpx     #3                                             ; Fill all three cells on every change
                        bcc     srqLetter
                        long    m
                        rts
restored                dc      c'RESTORED'
settings                dc      c'OFFON '

; A long interrupt can keep the main loop from seeing a vertical blank.
; Time completed replies against the IIgs clock so those gaps count too.
; Skip the partial second after startup and each change of mode.
rate                    pea     0                                              ; Reserve eight bytes for ReadTimeHex
                        pea     0
                        pea     0
                        pea     0
                        ldx     #$0D03                                         ; Miscellaneous Tool Set, ReadTimeHex
                        jsl     $E10000                                        ; Ask the real-time clock for the current time
                        pla                                                    ; Seconds and minutes are in the first word
                        and     #255                                           ; Keep just the seconds
                        plx                                                    ; Discard the other three words
                        plx
                        plx
                        ldx     timed                                          ; Have we seen any clock reading this time?
                        beq     firstTime                                      ; Start watching for the first full second
                        cmp     second                                         ; Has the seconds field changed?
                        beq     sameTime                                       ; Another reply in the current second
                        sta     second                                         ; Remember the new time for the next reply
                        cpx     #1                                             ; Was this the first change of second?
                        beq     beginTime                                      ; Discard the initial fraction of a second
                        ldx     #$200+22                                       ; Keep the OFF reading in its own column
                        lda     register3                                      ; Which setting produced these replies?
                        bit     #$2000
                        beq     printRate
                        ldx     #$200+33                                       ; Keep ON beside it for comparison
printRate               phx                                                    ; Keep the start of this mode's two fields
                        lda     samples                                        ; Replies counted in the preceding second
                        jsr     byte                                           ; Like the log, 3C means sixty
                        plx                                                    ; The slash separates the latest and lowest
                        ldy     #0                                             ; The first low count belongs to OFF
                        cpx     #$200+22
                        beq     checkLow                                       ; Still in the first column
                        ldy     #2                                             ; The second word belongs to ON
checkLow                cmp     lowest,y                                       ; Has this mode seen a slower second?
                        bcs     newTime                                        ; Keep the earlier low while the bus is idle
                        sta     lowest,y                                       ; Remember it until the program exits
                        inx
                        inx
                        inx                                                    ; Skip the two digits and the slash
                        jsr     byte                                           ; Print the new low next to the latest count
                        bra     newTime
firstTime               sta     second                                         ; Remember the first reading after a switch
                        inc     timed                                          ; We still need a full second
                        rts
beginTime               inc     timed                                          ; We have reached a second boundary
newTime                 stz     samples                                        ; Start counting the new interval
sameTime                inc     samples                                        ; Include the reply that just came in
                        rts

; The high bit at $C019 tells us when the display is in vertical blank.
; Wait for active video first so two calls cannot count the same blank
; twice.
vbl                     short   m                                              ; Read the video switch as a byte
active                  lda     >$E0C019                                       ; Check for the end of the previous blank
                        bmi     active                                         ; Bit 7 still set, wait for active video
blank                   lda     >$E0C019                                       ; The screen is being drawn now
                        bpl     blank                                          ; Wait until bit 7 comes on again
                        long    m                                              ; Return with A wide for the counters
                        rts

; Render only in the main loop. Ignore the empty slot in a two-byte pair.
event                   cmp     #$FF                                           ; Test for an unused event byte
                        bne     record                                         ; Keep either a real press or a real release
                        rts
record                  sta     raw                                            ; Save the full code including its up bit
                        stz     idle                                           ; Restart the idle timeout
                        inc     count                                          ; Number each event separately
                        cmp     #$01                                           ; Did the raw reader see S go down?
                        bne     testRelease
                        inc     sDown                                          ; Arm the switch until its matching release
                        bra     scroll                                         ; Repeated presses alone do not switch
testRelease             cmp     #$81                                           ; S released
                        bne     isReturn                                       ; Check for the other command
                        lda     sDown                                          ; A system key may have switched on the press
                        beq     scroll                                         ; Ignore a release with no raw press
                        stz     sDown                                          ; Require a fresh press for the next change
                        inc     toggle                                         ; Finish the pair before changing the device
                        bra     scroll
isReturn                cmp     #$A4                                           ; Return released
                        bne     scroll                                         ; All events still go into the log
                        inc     quitFlag                                       ; Leave only after the second event

; Rows 8-15 are $80 bytes apart. Keep the newest event at the top.
scroll                  ldx     #32                                            ; Move 34 columns, two at a time from the right
moveRow                 lda     >$E0072A,x                                     ; Pick up two characters on row 14
                        sta     >$E007AA,x                                     ; Make room by replacing the oldest row
                        lda     >$E006AA,x                                     ; Copy bottom to top so we can still read row 13
                        sta     >$E0072A,x
                        lda     >$E0062A,x
                        sta     >$E006AA,x                                     ; One word on row 12 moves down to row 13
                        lda     >$E005AA,x
                        sta     >$E0062A,x
                        lda     >$E0052A,x
                        sta     >$E005AA,x
                        lda     >$E004AA,x
                        sta     >$E0052A,x
                        lda     >$E0042A,x                                     ; Finish with the former top row of the log
                        sta     >$E004AA,x                                     ; Its contents now appear on row 9
                        dex
                        dex                                                    ; Back up two character cells
                        bpl     moveRow                                        ; Repeat through the first pair of columns
                        ldx     #$28+2                                         ; Row 8 starts at offset $28 on text page 1
                        lda     count                                          ; Give the newest row its sequence number
                        jsr     hex                                            ; Write four hex digits
                        ldx     #$28+12                                        ; Column 12 holds the complete event byte
                        lda     raw                                            ; The high bit still shows the key direction
                        jsr     byte                                           ; Write two digits, keeping A intact
                        and     #$7F                                           ; Remove the release bit to identify the key
                        ldx     #$28+19                                        ; Put the base code beside the raw code
                        jsr     byte                                           ; Now a press and release show the same key

; Highlight the ten game keys independently. Other keys still show raw
; and base codes in the log. Each name occupies five columns.
                        ldx     #0                                             ; Start at the first key in the table
findKey                 cmp     codes,x                                        ; Compare the base code with this key
                        beq     matched                                        ; Found the name and the indicator column
                        inx
                        inx                                                    ; One word per entry
                        cpx     #24                                            ; Ten controls, Return and S
                        bcc     findKey                                        ; Look at the next code
                        bra     name                                           ; Index 12 selects a blank for unknown keys
matched                 cpx     #20                                            ; Only the first ten keys have stars
                        bcs     name                                           ; Log Return and S without marking them
                        phx                                                    ; Keep the table offset for the key name
                        lda     columns,x                                      ; Look up its marker on the HELD row
                        tax                                                    ; X now points to that column
                        lda     raw                                            ; Go back to the unmasked event
                        bit     #$80                                           ; Bit 7 distinguishes up from down
                        bne     lift                                           ; A release erases only its own star
                        lda     #$AA                                           ; '*'
                        bra     mark                                           ; A press puts the star on screen
lift                    lda     #$A0                                           ; A space with its high bit set
mark                    short   m                                              ; Write just one character
                        sta     >$E00700,x                                     ; Place the marker in the selected column
                        long    m                                              ; Return A to word size
                        plx                                                    ; Recover the key table offset

; The code table uses two bytes per key and names uses five. Divide the
; byte offset by two, then multiply the key number by five with two shifts
; and an add.
name                    txa                                                    ; X is still the offset into codes
                        lsr     a                                              ; All offsets are even, so carry becomes clear
                        sta     index                                          ; Keep one copy of the key number
                        asl     a
                        asl     a                                              ; Now we have four times the key number
                        adc     index                                          ; Add the saved copy to make five
                        tay                                                    ; Y points to the first letter
                        ldx     #$28+23                                        ; Start the name in column 23 of the log
                        short   m                                              ; Work one character at a time
letters                 lda     names,y                                        ; Read the next letter or space
                        ora     #$80                                           ; High bit set gives normal Apple II text
                        sta     >$E00400,x                                     ; Write it on text page 1
                        iny                                                    ; Advance in the name table
                        inx                                                    ; Move one column to the right
                        cpx     #$28+28                                        ; Stop after five characters
                        bcc     letters
                        ldy     #0                                             ; DOWN starts at offset zero
                        lda     raw                                            ; Recover the direction from the raw byte
                        bpl     action                                         ; High bit clear means a press
                        ldy     #4                                             ; UP starts four bytes later
action                  lda     actions,y                                      ; Pick a letter of the action
                        ora     #$80                                           ; Show it in normal video
                        sta     >$E00402,x                                     ; Leave a two-column gap after the key name
                        iny
                        inx
                        cpx     #$28+32                                        ; Allow four characters for either action
                        bcc     action                                         ; Copy the padding spaces after UP as well
                        long    m                                              ; Return ready to handle the next word
                        rts

; The soft switches change the display when accessed. Read their status
; first so we can reverse the changes on exit. The bank $E0 addresses reach
; the IIgs hardware even with our own data bank selected.
display                 short   m                                              ; Read and write individual switch bytes
                        lda     >$E0C029                                       ; Save the current IIgs video control setting
                        sta     video
                        lda     >$E0C01F                                       ; Was 80-column text on?
                        sta     wide
                        lda     >$E0C01A                                       ; Were we in text or graphics?
                        sta     textOn
                        lda     >$E0C01C                                       ; Which of the two text pages was selected?
                        sta     page
                        lda     #$41                                           ; Select the classic Apple II display
                        sta     >$E0C029                                       ; Leave Super Hi-Res for the text test
                        sta     >$E0C051                                       ; Turn text on
                        sta     >$E0C054                                       ; Display page 1
                        sta     >$E0C00C                                       ; Use 40 columns so all cells are in main memory
; Write only visible cells, leaving the text page screen holes alone.
                        ldy     #0                                             ; Begin with the top screen row
nextRow                 long    m                                              ; Read a two-byte row address
                        lda     rows,y                                         ; Find its offset from $0400
                        tax                                                    ; X will walk across that row
                        short   m                                              ; Switch back to character bytes
                        iny
                        iny                                                    ; Advance to the next row table entry
                        phy                                                    ; Save that index while Y counts cells
                        ldy     #40                                            ; Only 40 characters are visible
clear                   lda     #$A0                                           ; Normal video space
                        sta     >$E00400,x                                     ; Clear this text cell
                        inx                                                    ; Move to the next column
                        dey
                        bne     clear                                          ; Stop at the end of the visible row
                        ply                                                    ; Recover the next table offset
                        cpy     #48                                            ; 24 row addresses take 48 bytes
                        bcc     nextRow                                        ; Finish the whole text screen
                        ldy     #0                                             ; Start with the first caption
line                    long    m                                              ; Each label begins with a two-byte offset
                        lda     labels,y                                       ; Read its position on the page
                        bmi     filled                                         ; $FFFF marks the end of the captions
                        tax                                                    ; X holds the destination
                        iny
                        iny                                                    ; Y now points at the first character
                        short   m                                              ; The rest of the record is a byte string
banner                  lda     labels,y                                       ; Fetch one letter of the caption
                        iny
                        cmp     #0                                             ; Zero terminates each string
                        beq     line                                           ; Read the next offset as a word
                        ora     #$80                                           ; Turn on the normal text bit
                        sta     >$E00400,x                                     ; Put the letter at the current column
                        inx
                        bra     banner                                         ; Continue up to the terminator
; Inverse video on the title and event headings.
filled                  short   m
                        ldx     #39                                            ; Start in the last visible column
invert                  lda     >$E00400,x                                     ; Read one cell of the title
                        and     #$3F                                           ; Clear the top two bits for inverse text
                        sta     >$E00400,x                                     ; Write it back in the same place
                        lda     >$E00780,x                                     ; The event headings are on row 7
                        and     #$3F                                           ; Give them the same inverse strip
                        sta     >$E00780,x
                        dex                                                    ; Move one column to the left
                        bpl     invert                                         ; Include column zero
                        long    m
                        rts

screenOff               short   m                                              ; Restore the text switches one by one
                        lda     wide                                           ; Check the saved column mode
                        bpl     narrow                                         ; The display is already set for 40 columns
                        sta     >$E0C00D                                       ; Re-enable 80 columns if previously in use
narrow                  lda     page                                           ; Which page did we start on?
                        bpl     first                                          ; Leave page 1 alone if it was selected
                        sta     >$E0C055                                       ; Go back to page 2
first                   lda     textOn                                         ; Check the old text switch
                        bmi     text                                           ; Already in the desired text mode
                        sta     >$E0C050                                       ; Select graphics again
text                    lda     video                                          ; Get back the original IIgs video control
                        sta     >$E0C029                                       ; Restore it after the classic switches
                        long    m
                        rts

; X gives a text page offset. Use two digits for byte values and four for
; word counters. All numbers are hexadecimal, just like the event log.
stats                   ldx     #$050+33                                       ; BUSY counts rejections separately
                        lda     busy                                           ; An accepted request can instead show WAIT
                        jsr     hex
                        ldx     #$100+7                                        ; First line of figures below the settings
                        lda     adbTalk                                        ; Show which keyboard we are talking to
                        jsr     byte
                        ldx     #$100+20                                       ; Move to the saved mode field
                        lda     adbMode                                        ; Show the original controller setting
                        jsr     byte
                        ldx     #$100+34                                       ; Leave space for a four-digit error code
                        lda     error                                          ; Most recent Toolbox failure
                        jsr     hex
                        ldx     #$180+9                                        ; Second line of figures
                        lda     frames                                         ; Refreshes seen by the polling loop
                        jsr     hex
                        ldx     #$180+25                                       ; Next field on the same row
                        lda     replies                                        ; Count even empty replies
                        jsr     hex
                        ldx     #$180+37                                       ; Last field, just two digits
                        lda     waiting                                        ; Consecutive waits for the current reply
                        jsr     byte
                        rts
hex                     xba                                                    ; Bring the high byte down first
                        jsr     byte                                           ; Print it as two hex digits
                        xba                                                    ; Get the original low byte back
                        jsr     byte                                           ; Print the last two digits
                        inx                                                    ; Leave a space after the word
                        rts
byte                    pha                                                    ; Keep the original value for the caller
                        lsr     a                                              ; Shift the upper nibble down four places
                        lsr     a
                        lsr     a
                        lsr     a
                        jsr     digit                                          ; Print it first
                        pla                                                    ; Return to the original value
                        pha                                                    ; Keep a copy through the second call
                        jsr     digit                                          ; digit will mask off the high bits
                        pla                                                    ; Return with A unchanged
                        rts
digit                   and     #$F                                            ; A hex digit needs just four bits
                        tay                                                    ; Use it as an index from 0 to 15
                        short   m                                              ; One screen cell is one byte
                        lda     digits,y                                       ; Map 10..15 to the letters A..F
                        ora     #$80                                           ; Set the normal text bit
                        sta     >$E00400,x                                     ; Write the character at offset X
                        inx                                                    ; Advance to the next cell
                        long    m                                              ; Resume word arithmetic
                        rts
digits                  dc      c'0123456789ABCDEF'

; Text rows are interleaved in groups of eight. After seven jumps of $80
; the next group starts only 40 bytes past the first one. Store the offsets
; explicitly so clearing a row never overwrites a screen hole.
rows                    dc      i2'$000,$080,$100,$180,$200,$280,$300,$380'
                        dc      i2'$028,$0A8,$128,$1A8,$228,$2A8,$328,$3A8'
                        dc      i2'$050,$0D0,$150,$1D0,$250,$2D0,$350,$3D0'

; Each label has a page offset, the text and a final zero byte.
labels                  dc      i2'$000',c'  APPLE IIGS   /   ADB KEYBOARD TEST',i1'0'
                        dc      i2'$080',c'  SRQ ---    REG 3 SAVED ----  NOW ----',i1'0'
                        dc      i2'$100',c'  TALK --     SAVED --      ERROR ----',i1'0'
                        dc      i2'$180',c'  FRAMES ----    REPLIES ----   WAIT --',i1'0'
                        dc      i2'$200',c'  REPLIES/SEC     OFF --/--   ON --/--',i1'0'
                        dc      i2'$280',c'  HELD   1  2  A  Z  O  I  SP  P  Q  ESC',i1'0'
                        dc      i2'$380',c'  EVENT    RAW     KEY       ACTION',i1'0'
                        dc      i2'$050',c'  SYSTEM KEY -- (ASCII)     BUSY ----',i1'0'
                        dc      i2'$0D0',c'  HOLD O + A, TAP SPACE, THEN LIFT A.',i1'0'
                        dc      i2'$150',c'  ONLY O SHOULD STILL HAVE A STAR.',i1'0'
                        dc      i2'$1D0',c'  S SWITCHES SRQ. OFF IS DEFENDER.',i1'0'
                        dc      i2'$250',c'  ON REVERTS AFTER 10 SEC WITHOUT KEYS.',i1'0'
                        dc      i2'$2D0',c'  LAST/LOW IN HEX. 3C = 60 PER SECOND.',i1'0'
                        dc      i2'$3D0',c'  RETURN QUITS  /  2 MIN IDLE EXIT',i1'0'
                        dc      i2'$FFFF'                                      ; End of the list of fixed captions

; Match physical ADB codes in this order. The first ten have stars in the
; HELD row. Return and S have names only. The final blank name catches
; every other code.
codes                   dc      i2'$12,$13,$00,$06,$1F,$22,$31,$23,$0C,$35,$24,$01'
columns                 dc      i2'9,12,15,18,21,24,27,31,34,38'
names                   dc      c'1    2    A    Z    O    I    '
                        dc      c'SPACEP    Q    ESC  RET  S         '
actions                 dc      c'DOWNUP  '                                    ; Four characters for each direction
video                   ds      2                                              ; Original IIgs video setting
frames                  ds      2                                              ; Refreshes seen by the main loop
count                   ds      2                                              ; Real key events seen, excluding $FF
raw                     ds      2                                              ; Key code including the up bit
index                   ds      2                                              ; Scratch space for the five-byte name lookup
wide                    ds      1                                              ; Saved 80-column status
page                    ds      1                                              ; Saved text page selection
textOn                  ds      1                                              ; Original text or graphics mode
replies                 ds      2                                              ; Completed TALKs, including empty ones
waiting                 ds      2                                              ; Frames waiting for a reply, capped at $FF
idle                    ds      2                                              ; Polls since the last press or release
busy                    ds      2                                              ; Polls rejected because the bus was busy
submitted               ds      2                                              ; An accepted TALK is due to be counted
timed                   ds      2                                              ; 0 before sampling, 1 partial, 2 full seconds
second                  ds      2                                              ; Seconds field of the last clock reading
lowest                  dc      i2'$FFFF,$FFFF'                                ; First full second sets each mode's low
samples                 ds      2                                              ; Completed replies this second
wanted                  ds      2                                              ; Requested value of register 3 bit 13
sDown                   ds      2                                              ; Raw S press still waiting for its release
grace                   ds      2                                              ; Frames for the system to see the release
systemChar              dc      i2'0'                                          ; Last ASCII character supplied by the system
toggle                  ds      2                                              ; Set by the release of S
error                   ds      2                                              ; Last Toolbox or verification error
quitFlag                ds      2                                              ; Set by the release of Return
                        END
