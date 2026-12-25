; Link after CLIPTABLE to keep the gameplay code at its tested addresses.
; The firmware can spend several refreshes handling an unclaimed SRQ.
; Use one explicit TALK reader and silence only this keyboard's requests.
                        copy    src/globals.asm
KEYBOARDMODE            START

; A keyboard normally raises a service request (SRQ) when it has data.
; During play we ask directly once per update. Save the keyboard's own SRQ
; setting separately from the controller's automatic polling mode so we can
; put both back as we found them.
; Keep register 3 probes out of the normal keyboard packet buffer.
takeKeyboard            entry
                        jsr     readReg3                                       ; Ask the device for its present settings
                        bcs     tkFailed                                       ; Nothing to undo if the first probe failed
                        lda     register3                                      ; Keep the complete two-byte reply
                        sta     savedReg                                       ; Later probes overwrite register3
                        jsr     takeDevice                                     ; Switch to explicit polling if necessary
                        bcs     tkUndo                                         ; Even a partial takeover needs a handoff
                        jsr     readReg3                                       ; Ask what actually changed on the device
                        bcs     tkUndo                                         ; Recover from a failed read as well
                        jsr     checkManual                                    ; Check the keyboard and the controller
                        bcc     tkReturn                                       ; Both agree, start the game
tkUndo                  jsr     restoreKeyboard                                ; Undo whichever steps we attempted
tkFailed                sec                                                    ; Tell the caller that takeover failed
tkReturn                rts                                                    ; Carry clear is the only way into play

; The second Esc is consumed before a new request is issued. Defer
; unloading for any outstanding callback, including an exit on init error.
restoreKeyboard         entry
rkDrain                 lda     adbPending                                     ; Is a normal key read still in progress?
                        and     #255                                           ; adbPending is just one byte
                        beq     rkIdle                                         ; No callback can still be writing a key packet
                        jsr     nextRaster                                     ; Let interrupts run until the raster wraps
                        bra     rkDrain                                        ; Check again before unloading
rkIdle                  jsr     drainReg                                       ; Wait for any register 3 reply as well
                        lda     #15                                            ; Allow several attempts at the handoff
                        sta     restoreTries
rkTry                   jsr     handBack                                       ; Restore just the settings we changed
                        bcc     rkReturn                                       ; Readback agrees with the original settings
                        jsr     nextRaster                                     ; Give the bus time between attempts
                        dec     restoreTries                                   ; Count one failed attempt
                        bne     rkTry                                          ; Retry any steps still outstanding
                        sec                                                    ; Report failure after the last try
rkReturn                rts

drainReg                lda     regPending                                     ; The mode probe uses its own pending flag
                        beq     drDone                                         ; No outstanding register 3 request
                        jsr     nextRaster                                     ; Wait with ADB interrupts still enabled
                        bra     drainReg                                       ; The callback clears the flag when finished
drDone                  rts

savedReg                entry
                        dc      i2'0'                                          ; Keyboard register 3 on entry
playReg                 entry
                        dc      i2'0'                                          ; What we read back before starting play
register3               entry
                        dc      i2'0'                                          ; Most recent reply from the keyboard
regPending              dc      i2'0'                                          ; Keep the callback resident while this is set
regRetries              ds      2                                              ; Attempts left if the ADB tool is busy
wrapCount               ds      2                                              ; Refresh boundaries still to wait for
lastLine                ds      2                                              ; Last raster sample in the wrap check


; The controller can be polling automatically or already in manual mode.
; The keyboard can have service requests enabled in either case. Test the
; two independently and record each change before issuing it.
takeDevice              lda     savedReg                                       ; Look at the original register 3 reply
                        cmp     #$FFFF                                         ; An empty TALK leaves this marker behind
                        beq     ptUnknown                                      ; Do not guess the old SRQ setting
                        lda     adbTalk                                        ; Use the same keyboard as readKeys
                        and     #15                                            ; The device address occupies four bits
                        sta     keyAddress                                     ; Keep it for the SRQ list lookup
                        lda     adbMode                                        ; Now check the saved controller mode
                        and     #1                                             ; Bit 0 means the keyboard is manual
                        bne     ptManual                                       ; Leave a pre-existing manual mode alone
                        inc     modeChanged                                    ; We owe the system a return to automatic
                        lda     #0                                             ; Ask kiResume for the mode change
                        jsr     kiResume                                       ; set manual bit only
                        bcs     ptDone                                         ; Pass a Toolbox failure back to takeKeyboard
ptManual                lda     savedReg                                       ; Check the device independently of its mode
                        and     #$2000                                         ; Bit 13 enables keyboard service requests
                        beq     ptOK                                           ; Already quiet, leave it that way
                        inc     restoreSRQ                                     ; Remember to re-enable requests at handoff
                        lda     #1                                             ; Select the second operation in kiResume
                        jsr     kiResume                                       ; SendInfo disableSRQ ($7x)
                        bcs     ptDone                                         ; Let the caller undo a failed change
                        jsr     settleADB                                      ; Allow the new setting to take effect
ptOK                    clc                                                    ; Takeover commands complete, verify them next
ptDone                  rts
ptUnknown               lda     #$F001                                         ; No reliable starting state to restore
                        sec                                                    ; Signal the error in carry
                        rts
settleADB               entry
                        lda     #2                                             ; Allow two raster wraps
                        jmp     waitRaster                                     ; Share the same wait on entry and exit

; Verify the takeover before starting the game.
; Register 3 bits 8..11 change on TALK. Check SR enable and handler ID.
checkManual             lda     register3                                      ; Inspect the second keyboard reply
                        sta     playReg                                        ; Keep a copy for comparison in the debugger
                        cmp     #$FFFF                                         ; Did the callback leave the empty marker?
                        beq     pcMissing                                      ; No settings returned, abort the takeover
                        bit     #$2000                                         ; Can this device still request service?
                        bne     pcOn                                           ; Do not enter play with requests enabled
                        eor     savedReg                                       ; Set each bit that differs from the original
                        and     #255                                           ; Only compare the low byte, the handler ID
                        bne     pcHandler                                      ; The device handler should be unchanged
                        jsr     getMode                                        ; Read the controller's mode independently
                        bcs     pcDone                                         ; Propagate any Toolbox error
                        lda     modeReadback                                   ; Use the returned mode byte
                        and     #1                                             ; Check only the manual keyboard bit
                        beq     pcMode                                         ; Automatic polling is still active
                        clc                                                    ; The checks all passed
pcDone                  rts
pcMissing               lda     #$F004                                         ; Missing register 3 reply
                        sec
                        rts
pcOn                    lda     #$F005                                         ; Service requests still enabled
                        sec
                        rts
pcHandler               lda     #$F006                                         ; Handler ID changed during takeover
                        sec
                        rts
pcMode                  lda     #$F007                                         ; Controller failed to enter manual mode
                        sec
                        rts
getMode                 pea     1                                              ; Request one mode byte
                        pea     modeReadback|-16                               ; Pass the bank and low address of the result
                        pea     modeReadback
                        pea     $0A                                            ; Controller command to read the current mode
                        ldx     #$0A09                                         ; ReadKeyMicroData in the ADB Tool Set
                        jsl     TOOLBOXROM                                     ; Leave the status for the caller
                        rts

; Foreground only, with interrupts enabled and the game request drained.
; Restore automatic polling first if we took it over. The manual entry
; case keeps its existing system owner. Do not blindly issue enableSRQ.
handBack                lda     modeChanged                                    ; Did we put the controller in manual mode?
                        beq     prEnable                                       ; No, preserve the system's original mode
                        jsr     clearManual                                    ; Clear only the manual keyboard bit
                        bcs     psReturn                                       ; Retry later if the Toolbox refused
                        jsr     getMode                                        ; Read back the result before proceeding
                        bcs     psReturn
                        lda     modeReadback                                   ; Compare current and original mode bytes
                        eor     adbMode                                        ; Each changed bit becomes a one
                        and     #1                                             ; Ignore changes unrelated to the keyboard
                        bne     psWrongMode                                    ; Bit 0 should be back where it started
                        stz     modeChanged                                    ; No need to repeat this step on a retry
prEnable                lda     restoreSRQ                                     ; Did we silence a request-enabled keyboard?
                        beq     psGood                                         ; Nothing else to restore
                        jsr     ensureOwner                                    ; Check for a handler before enabling requests
                        bcs     psReturn                                       ; Leave SRQ disabled if registration failed
                        lda     #$50                                           ; Enable service requests on this device
                        jsr     keyboardSRQ                                    ; keyboardSRQ adds the configured address
                        php                                                    ; Save the success or failure in carry
                        pha                                                    ; Keep the Toolbox result as well
                        jsr     settleADB                                      ; Wait while the handler is still installed
                        jsr     releaseOwner                                   ; Remove only our temporary registration
                        pla                                                    ; Recover the original Toolbox result
                        plp                                                    ; Restore its carry flag too
                        bcs     psReturn                                       ; Tell the retry loop if enableSRQ failed
                        jsr     readReg3                                       ; Check what the device reports now
                        bcs     psReturn                                       ; A failed probe calls for another attempt
                        lda     register3                                      ; Inspect the new reply
                        cmp     #$FFFF                                         ; An empty reply still holds the marker
                        beq     psEmpty                                        ; Avoid mistaking $FFFF for enabled SRQ
                        eor     savedReg                                       ; Compare this reply with the original
                        bit     #$2000                                         ; Only the SRQ bit matters for this check
                        bne     psOff                                          ; It was enabled on entry and is still off
                        stz     restoreSRQ                                     ; This part of the handoff is complete
psGood                  clc                                                    ; Nothing left to restore
psReturn                rts
psWrongMode             lda     #$F002                                         ; Keyboard mode did not return to its old state
                        sec
                        rts
psOff                   lda     #$F003                                         ; SRQ readback differs from the original
                        sec
                        rts
psEmpty                 lda     #$F004                                         ; No register 3 data to verify
                        sec
                        rts

; Apple requires SRQPoll before enableSRQ. Inspect the ROM 01/03
; service request list. A matching entry is already sufficient.
; Where absent, register only for the handoff, after gameplay has ended.
ensureOwner             entry
                        lda     >$E10FD8                                       ; Read the ROM's SRQ list count using bank $E1
                        and     #255                                           ; The count occupies just one byte
                        cmp     #17                                            ; There are only 16 possible device addresses
                        bcs     pgBad                                          ; Refuse to walk beyond the end of the list
                        asl     a                                              ; Four bytes per entry
                        asl     a
                        tax                                                    ; X now selects the last entry
                        beq     pgAdd                                          ; No entries, supply our own
pgLoop                  lda     >$E11546,x                                     ; Read an address from the list in bank $E1
                        and     #255                                           ; Drop the following byte
                        cmp     keyAddress                                     ; Does this entry belong to our keyboard?
                        beq     pgOK                                           ; An existing registration will do
                        dex
                        dex
                        dex
                        dex                                                    ; Back up one complete entry
                        bne     pgLoop                                         ; Keep looking through the first entry
pgAdd                   pea     duringHandoff|-16                              ; Give SRQPoll a temporary callback address
                        pea     duringHandoff
                        lda     keyAddress                                     ; Register for this keyboard only
                        pha
                        ldx     #$1409                                         ; SRQPoll, tool $14 in set $09
                        jsl     TOOLBOXROM                                     ; Register before turning requests back on
                        bcs     pgReturn                                       ; Failure leaves no entry of ours to remove
                        inc     ownEntry                                       ; Remember that we added this one
pgOK                    clc                                                    ; The keyboard now has an owner
pgReturn                rts
pgBad                   lda     #$F008                                         ; Invalid count, leave the list untouched
                        sec
                        rts
duringHandoff           clc                                                    ; The temporary handler has no game work to do
                        rtl                                                    ; Return across banks to the Toolbox

; Keep the callback resident until the Toolbox releases our entry.
; Never delete another owner's entry, even when it is also the keyboard.
releaseOwner            entry
                        lda     ownEntry                                       ; Did we add an entry during this handoff?
                        beq     pmEnd                                          ; Leave existing system entries alone
pmAgain                 lda     keyAddress                                     ; Try to remove the entry for this keyboard
                        pha
                        ldx     #$1509                                         ; SRQRemove in the ADB Tool Set
                        jsl     TOOLBOXROM                                     ; The system may still hold the callback address
                        bcc     pmDone                                         ; Safe to unload once removal succeeds
                        jsr     nextRaster                                     ; Wait for a fresh raster before trying again
                        bra     pmAgain                                        ; Keep the handler available until released
pmDone                  stz     ownEntry                                       ; No outstanding registration of our own
pmEnd                   rts

restoreTries            dc      i2'0'                                          ; Remaining attempts to restore the settings
modeChanged             dc      i2'0'                                          ; We took over automatic polling
modeReadback            dc      i2'0'                                          ; Result buffer for getMode
keyAddress              dc      i2'0'                                          ; Low four bits of the keyboard address
restoreSRQ              dc      i2'0'                                          ; We need to restore the original SRQ bit
ownEntry                entry
                        dc      i2'0'                                          ; Temporary entry still points to our code


; TALK register 3 reads the device settings. Set a marker for an empty
; reply and let the completion routine replace it. A busy Toolbox did not
; accept our request, so there is no callback to wait for in that case.
readReg3                entry
                        lda     #10                                            ; Allow ten attempts for a busy controller
                        sta     regRetries                                     ; Keep the count across Toolbox calls
orAgain                 lda     #$FFFF                                         ; Start with the empty reply marker
                        sta     register3
                        inc     regPending                                     ; Set the flag before the callback can run
                        pea     regCallback|-16                                ; Supply the bank and address of regCallback
                        pea     regCallback
                        lda     adbTalk                                        ; Start with TALK register 0 for this keyboard
                        ora     #$30                                           ; Select register 3 instead, same device
                        pha                                                    ; Put the command on the Toolbox stack
                        ldx     #$0D09                                         ; AsyncADBReceive
                        jsl     TOOLBOXROM                                     ; Completion can arrive while we are waiting
                        bcc     orWait                                         ; Accepted, wait for the reply
                        cmp     #$0982                                         ; Did the tool report busy?
                        bne     orFault                                        ; Handle other errors separately
                        stz     regPending                                     ; Nothing pending for a rejected busy request
                        jsr     nextRaster                                     ; Give the controller another refresh
                        dec     regRetries                                     ; One fewer attempt
                        bne     orAgain                                        ; Try the same command again
                        lda     #$0982                                         ; Return the busy code after the last attempt
orFault                 pha                                                    ; Keep the error across the wait
                        jsr     drainReg                                       ; Do not leave a pending callback behind
                        pla                                                    ; Recover the Toolbox result
                        sec                                                    ; Return failure
                        rts
orWait                  jsr     drainReg                                       ; Wait until regCallback has published the word
                        clc                                                    ; The caller will check for an empty response
                        rts

; The Toolbox enters in native mode with one-byte registers and a long
; pointer at 4,S. Saving the direct page moves that pointer to 6,S. Use the
; stack as the direct page so [6] follows it through any bank.
                        longa   off                                            ; Assemble the callback for 8-bit A
                        longi   off                                            ; Y will also be a single byte
regCallback             phd                                                    ; Save the system's direct page
                        tsc                                                    ; Copy the full stack pointer into A
                        tcd                                                    ; Make the stack the temporary direct page
                        lda     [6]                                            ; Read the reply flag through the pointer
                        beq     orEmpty                                        ; Leave $FFFF in the result on an empty TALK
                        ldy     #1                                             ; Skip past the reply flag
                        lda     [6],y                                          ; Fetch the first byte of the device word
                        sta     >register3+1                                   ; Store it at the high end of the 65816 word
                        iny                                                    ; Move to the other byte
                        lda     [6],y
                        sta     >register3                                     ; Put the low byte at the lower address
orEmpty                 lda     #0                                             ; Both paths complete the request
                        sta     >regPending                                    ; Only clear the flag after storing the data
                        pld                                                    ; Restore the caller's direct page
                        clc                                                    ; Return success to the Toolbox
                        rtl                                                    ; Use the caller's full bank and address
                        longa   on                                             ; Resume assembling for 16-bit registers
                        longi   on

waitRaster              sta     wrapCount                                      ; A counts raster wraps to wait for
owNext                  jsr     nextRaster                                     ; Wait for one refresh boundary
                        dec     wrapCount                                      ; Count off the wrap we just saw
                        bne     owNext                                         ; Repeat for any remaining wraps
                        rts
nextRaster              jsr     screenRaster                                   ; Sample the current beam position
                        sta     lastLine                                       ; Start the comparison here
otNext                  jsr     screenRaster                                   ; Sample again with interrupts enabled
                        cmp     lastLine                                       ; Is the new line lower in number?
                        sta     lastLine                                       ; STA keeps the carry from the comparison
                        bcs     otNext                                         ; Same or higher, still in this refresh
                        rts                                                    ; A smaller line means the raster wrapped

                        END
