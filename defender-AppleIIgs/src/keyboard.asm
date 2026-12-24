                        copy    src/globals.asm
                        mcopy   src/macros.asm

KEYBOARD                START

; ReadKeyMicroData returns the configured keyboard address in the low
; nibble of the first config byte. Keep the system ADB interrupt enabled.
keyboardInit            entry
                        pea     1
                        pea     adbMode|-16
                        pea     adbMode
                        pea     $0A
                        ldx     #$0A09
                        jsl     $E10000
                        bcs     kiDone
                        pea     3
                        pea     adbConfig|-16
                        pea     adbConfig
                        pea     $0B
                        ldx     #$0A09
                        jsl     $E10000
                        bcs     kiDone
                        lda     adbConfig
                        and     #$0F
                        ora     #$C0            ; TALK register 0
                        sta     adbTalk
                        jmp     takeKeyboard
; takeDevice calls this with 0 for manual mode and 1 for SRQ suppression.
kiResume                entry
                        and     #1
                        bne     kiManual
                        lda     #4              ; set manual keyboard bit
                        bra     setMode
; GS/OS can already be polling the keyboard from its SRQ list. Keep
; that handler installed but stop this keyboard requesting service
; while our explicit TALKs own register 0.
kiManual                lda     #$70            ; disable keyboard SRQ
                        bra     keyboardSRQ
kiDone                  rts

; readKeys only returns carry set after consuming a completed request.
; No interrupt can call back into the game after we return to GS/OS.
keyboardExit            entry
                        jmp     restoreKeyboard
                        ds      5               ; preserve the original polling layout
clearManual             entry
                        lda     #5              ; clear only the bit we set
setMode                 pea     1
                        pea     adbMask|-16
                        pea     adbMask
                        pha
                        bra     sendADB
keManual                lda     #$50            ; resume keyboard SRQ
keyboardSRQ             entry
                        sta     zTemp00
                        lda     adbTalk
                        and     #$0F
                        ora     zTemp00
                        pea     0
                        pea     0
                        pea     0
                        pha
sendADB                 ldx     #$0909          ; SendInfo
                        jsl     $E10000
                        rts

; Poll once per update, including title, demo and pause. Only the main
; loop touches the game masks. A tap can arrive as a single pair.
readKeys                entry
                        stz     zPressed
                        short   m
                        lda     adbPending
                        bne     rkWaiting
                        lda     adbHasData
                        beq     rkReady
                        stz     adbHasData
                        lda     adbPacket+1     ; high byte arrived first
                        jsr     keyEvent
                        lda     adbPacket
                        jsr     keyEvent
rkReady                 long    m
                        lda     zPressed
                        beq     rkPoll
                        bit     #IN_PAUSE
                        bne     rkPause
                        stz     zPaused
                        bra     rkPoll
rkPause                 lda     zPaused
                        bne     rkQuit
                        inc     zPaused
rkPoll                  short   m
                        inc     adbPending
                        long    m
                        pea     adbComplete|-16
                        pea     adbComplete
                        lda     adbTalk
                        pha
                        ldx     #$0D09          ; AsyncADBReceive
                        jsl     $E10000
                        bcc     rkDone
                        short   m
                        stz     adbPending      ; busy, retry next update
rkWaiting               long    m
                        clc
rkDone                  rts
rkQuit                  sec
                        rts

; ADB Toolbox calls back in 8-bit native mode with the buffer pointer
; at 4,S. The data bank and direct page need not belong to the game.
                        longa   off
                        longi   off
adbComplete             phd
                        tsc
                        tcd
                        lda     [6]
                        sta     >adbHasData
                        beq     acEmpty
                        ldy     #1
                        lda     [6],y
                        sta     >adbPacket
                        iny
                        lda     [6],y
                        sta     >adbPacket+1
acEmpty                 lda     #0
                        sta     >adbPending     ; publish the packet last
                        pld
                        clc
                        rtl

adbMask                 dc      i1'1'
adbMode                 entry
                        ds      1
adbConfig               ds      3
adbTalk                 entry
                        ds      2
adbPending              entry
                        dc      i1'0'
adbHasData              dc      i1'0'
adbPacket               ds      2

                        longi   on
keyEvent                cmp     #$FF
                        beq     keyDone
                        pha
                        and     #$7F
                        ldx     #IN_UP
                        cmp     #$00
                        beq     keyMap
                        ldx     #IN_DOWN
                        cmp     #$06
                        beq     keyMap
                        ldx     #IN_THRUST
                        cmp     #$1F
                        beq     keyMap
                        ldx     #IN_FIRE
                        cmp     #$31
                        beq     keyMap
                        ldx     #IN_FLIP
                        cmp     #$22
                        beq     keyMap
                        ldx     #IN_SMART
                        cmp     #$23            ; P
                        beq     keyMap
                        ldx     #IN_HYPER
                        cmp     #$0C            ; Q
                        beq     keyMap
                        ldx     #IN_START
                        cmp     #$12            ; 1
                        beq     keyMap
                        ldx     #IN_TWO
                        cmp     #$13            ; 2
                        beq     keyMap
                        ldx     #IN_PAUSE
                        cmp     #$35
                        beq     keyMap
                        pla
                        bmi     keyDone
                        lda     #$80            ; any other press resumes
                        tsb     zPressed
                        rts
keyMap                  pla
                        bmi     keyUp
                        long    m
                        txa
                        tsb     zHeld
                        bne     keyReturn       ; ignore repeats
                        tsb     zPressed
keyReturn               short   m
keyDone                 rts
keyUp                   long    m
                        txa
                        trb     zHeld
                        bra     keyReturn
                        longa   on
                        END
