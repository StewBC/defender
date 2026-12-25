                        copy    src/globals.asm
                        mcopy   src/macros.asm

KEYBOARD                START

; ADB is the Apple Desktop Bus. We ask the keyboard for individual key
; presses and releases so the ship can climb, thrust and fire together. The
; Toolbox delivers the reply later, through adbComplete.
; ReadKeyMicroData returns the configured keyboard address in the low
; nibble of the first config byte. Keep the system ADB interrupt enabled.
keyboardInit            entry
                        pea     1                                              ; Ask for one byte of keyboard mode
                        pea     adbMode|-16                                    ; Push the bank word of the result pointer
                        pea     adbMode                                        ; Follow it with the address in that bank
                        pea     $0A                                            ; Select the mode byte
                        ldx     #$0A09                                         ; ReadKeyMicroData in the ADB Tool Set
                        jsl     $E10000                                        ; Call the IIgs Toolbox dispatcher
                        bcs     kiDone                                         ; Carry set means the call failed
                        pea     3                                              ; This time get all three configuration bytes
                        pea     adbConfig|-16                                  ; Give the Toolbox a separate buffer
                        pea     adbConfig
                        pea     $0B                                            ; Select the keyboard and mouse configuration
                        ldx     #$0A09                                         ; Use the same tool for this read
                        jsl     $E10000
                        bcs     kiDone                                         ; Leave the keyboard untouched on error
                        lda     adbConfig                                      ; Both device addresses share the first byte
                        and     #$0F                                           ; Keep the keyboard's address
                        ora     #$C0                                           ; TALK register 0
                        sta     adbTalk                                        ; Save the command for every poll
                        jmp     takeKeyboard                                   ; Check the keyboard and take over polling
; takeDevice calls this with 0 for manual mode and 1 for SRQ suppression.
kiResume                entry
                        and     #1                                             ; Only the low bit chooses the operation
                        bne     kiManual                                       ; Already manual, silence service requests next
                        lda     #4                                             ; set manual keyboard bit
                        bra     setMode                                        ; Change just the keyboard mode bit
; GS/OS can already be polling the keyboard from its SRQ list. Keep
; that handler installed but stop this keyboard requesting service
; while our explicit TALKs own register 0.
kiManual                lda     #$70                                           ; disable keyboard SRQ
                        bra     keyboardSRQ                                    ; Send the command to the configured address
kiDone                  rts                                                    ; Pass the Toolbox error back to gameRun

; readKeys only returns carry set after consuming a completed request.
; No interrupt can call back into the game after we return to GS/OS.
keyboardExit            entry
                        jmp     restoreKeyboard                                ; Undo the changes recorded by takeKeyboard
                        ds      5                                              ; preserve the original polling layout
clearManual             entry
                        lda     #5                                             ; clear only the bit we set
setMode                 pea     1                                              ; Send a single byte to the controller
                        pea     adbMask|-16                                    ; Address of the bit mask, bank first
                        pea     adbMask
                        pha                                                    ; Put the set or clear command on top
                        bra     sendADB                                        ; Share the SendInfo call below
keManual                lda     #$50                                           ; resume keyboard SRQ
keyboardSRQ             entry
                        sta     zTemp00                                        ; Hold the command while we recover the address
                        lda     adbTalk                                        ; Start with our normal TALK command
                        and     #$0F                                           ; Strip off the TALK part
                        ora     zTemp00                                        ; Attach the address to the new command
                        pea     0                                              ; No extra data accompanies this command
                        pea     0                                              ; Supply a null pointer for the unused buffer
                        pea     0
                        pha                                                    ; Push the combined command and address
sendADB                 ldx     #$0909                                         ; SendInfo
                        jsl     $E10000                                        ; Return the Toolbox result in A and carry
                        rts

; zHeld follows the physical keys across updates. zPressed records just the
; new presses in this update. A quick press and release can set zPressed
; even when the key is already up again.
; Poll once per update, including title, demo and pause. Only the main
; loop touches the game masks. A tap can arrive as a single pair.
readKeys                entry
                        stz     zPressed                                       ; Start a fresh set of presses
                        short   m                                              ; The callback shares single-byte flags
                        lda     adbPending                                     ; Is the previous TALK still outstanding?
                        bne     rkWaiting                                      ; Keep the old held mask until it finishes
                        lda     adbHasData                                     ; Did the keyboard send any transitions?
                        beq     rkReady                                        ; An empty reply still lets us poll again
                        stz     adbHasData                                     ; Consume this packet once
                        lda     adbPacket+1                                    ; high byte arrived first
                        jsr     keyEvent                                       ; Apply the earlier transition first
                        lda     adbPacket                                      ; Get the second event or its $FF filler
                        jsr     keyEvent                                       ; A release here can clear the same held key
rkReady                 long    m                                              ; The input masks occupy two bytes each
                        lda     zPressed                                       ; Look for any fresh press
                        beq     rkPoll                                         ; No change to the pause state
                        bit     #IN_PAUSE                                      ; Was Esc among the new presses?
                        bne     rkPause                                        ; Give it priority over a simultaneous key
                        stz     zPaused                                        ; Any other press resumes a paused game
                        bra     rkPoll                                         ; Keep reading even during a pause
rkPause                 lda     zPaused                                        ; Was the game paused already?
                        bne     rkQuit                                         ; A second Esc quits without another TALK
                        inc     zPaused                                        ; First Esc pauses the game

; Publish the busy flag before calling the Toolbox. A reply can arrive
; before the call itself returns. Leave at most one request in flight.
rkPoll                  short   m                                              ; Address only the one-byte flag
                        inc     adbPending                                     ; The callback will clear it
                        long    m                                              ; Pass word-sized arguments on the stack
                        pea     adbComplete|-16                                ; Give the Toolbox the full callback address
                        pea     adbComplete
                        lda     adbTalk                                        ; Ask this keyboard for register 0
                        pha                                                    ; Push the command after the callback
                        ldx     #$0D09                                         ; AsyncADBReceive
                        jsl     $E10000                                        ; Allow the game to run while the reply arrives
                        bcc     rkDone                                         ; Accepted, leave adbPending to the callback
                        short   m                                              ; A rejected request has no callback
                        stz     adbPending                                     ; busy, retry next update
rkWaiting               long    m                                              ; Return to the game with 16-bit A
                        clc                                                    ; A delay or missed poll is no reason to quit
rkDone                  rts
rkQuit                  sec                                                    ; Ask the caller to leave the game
                        rts

; ADB Toolbox calls back in 8-bit native mode with the buffer pointer
; at 4,S. The data bank and direct page need not belong to the game.
                        longa   off                                            ; Match the widths set by the Toolbox
                        longi   off
adbComplete             entry
                        phd                                                    ; Save the caller's two-byte direct page
                        tsc                                                    ; Copy the stack pointer into A
                        tcd                                                    ; Use the stack as our temporary direct page
                        lda     [6]                                            ; PHD moved the buffer pointer from 4 to 6
                        sta     >adbHasData                                    ; Use a full address regardless of the data bank
                        beq     acEmpty                                        ; No key bytes to copy this time
                        ldy     #1                                             ; Step past the reply flag
                        lda     [6],y                                          ; Read the low byte of the returned word
                        sta     >adbPacket                                     ; This one will be processed second
                        iny                                                    ; Step to the high byte
                        lda     [6],y
                        sta     >adbPacket+1                                   ; Save the earlier event beside it
acEmpty                 lda     #0                                             ; Finish even when the reply was empty
                        sta     >adbPending                                    ; publish the packet last
                        pld                                                    ; Give the Toolbox its direct page back
                        clc                                                    ; Return success
                        rtl                                                    ; Return across banks to the Toolbox

adbMask                 dc      i1'1'                                          ; Change only bit 0 of the controller mode
adbMode                 entry
                        ds      1                                              ; Mode on entry, needed again on exit
adbConfig               ds      3                                              ; Address pair and two more config bytes
adbTalk                 entry
                        ds      2                                              ; TALK command shared with kbdmode
adbPending              entry
                        dc      i1'0'                                          ; Nonzero until the callback finishes
adbHasData              entry
                        dc      i1'0'                                          ; A completed packet is waiting for readKeys
adbPacket               entry
                        ds      2                                              ; Two raw keyboard transitions

; A has one raw ADB byte. Bit 7 distinguishes a release from a press. Match
; the remaining seven bits to a physical key, keeping the matching game
; mask in the 16-bit X register.
                        longi   on                                             ; Back in readKeys, the indexes are wide
keyEvent                cmp     #$FF                                           ; Is this an unused place in the packet?
                        beq     keyDone                                        ; Ignore it
                        pha                                                    ; Keep the press or release bit for later
                        and     #$7F                                           ; Compare only the physical key code
                        ldx     #IN_UP                                         ; Try the climb mask
                        cmp     #$00                                           ; A key
                        beq     keyMap
                        ldx     #IN_DOWN                                       ; Dive
                        cmp     #$06                                           ; Z key
                        beq     keyMap
                        ldx     #IN_THRUST                                     ; Accelerate
                        cmp     #$1F                                           ; O key
                        beq     keyMap
                        ldx     #IN_FIRE                                       ; Fire once per press
                        cmp     #$31                                           ; Space bar
                        beq     keyMap
                        ldx     #IN_FLIP                                       ; Reverse direction
                        cmp     #$22                                           ; I key
                        beq     keyMap
                        ldx     #IN_SMART                                      ; Spend a smart bomb
                        cmp     #$23                                           ; P
                        beq     keyMap
                        ldx     #IN_HYPER                                      ; Try hyperspace
                        cmp     #$0C                                           ; Q
                        beq     keyMap
                        ldx     #IN_START                                      ; Start a solo game
                        cmp     #$12                                           ; 1
                        beq     keyMap
                        ldx     #IN_TWO                                        ; Start a two-player game
                        cmp     #$13                                           ; 2
                        beq     keyMap
                        ldx     #IN_PAUSE                                      ; Pause or quit
                        cmp     #$35                                           ; Esc key
                        beq     keyMap                                         ; X now holds the mask for this key
                        pla                                                    ; No game control matched
                        bmi     keyDone                                        ; Ignore the release of an unrelated key
                        lda     #$80                                           ; any other press resumes
                        tsb     zPressed                                       ; Set a spare bit without losing other presses
                        rts

; TSB tests the old bits before it sets them. The zero flag says whether
; any of our mask was already present. TRB uses the same mask to clear just
; that key, leaving other held controls alone.
keyMap                  pla                                                    ; Recover the original event byte
                        bmi     keyUp                                          ; A set high bit means the key came up
                        long    m                                              ; Allow for keys in either byte of the mask
                        txa                                                    ; Move the selected mask into A
                        tsb     zHeld                                          ; Mark it held and test the old state
                        bne     keyReturn                                      ; ignore repeats
                        tsb     zPressed                                       ; Record the transition from up to down
keyReturn               short   m                                              ; The next packet byte needs 8-bit A
keyDone                 rts
keyUp                   long    m                                              ; Clear a bit in the full held word
                        txa                                                    ; Use the same mask as for a press
                        trb     zHeld                                          ; A release leaves zPressed alone
                        bra     keyReturn                                      ; Go back to byte mode before returning
                        longa   on                                             ; Following code expects word-sized A
                        END
