                        copy    src/globals.asm
                        mcopy   src/macros.asm

KEYBOARD                START

; Own keyboard register 0 while flying. ADB reports both transitions,
; so lifting climb doesn't cancel thrust. Leave mouse polling alone.
keyboardInit            entry
                        php
                        sei
                        short   m
                        lda     ADB_STATUS
                        sta     zADBStatus
                        and     #$EF
                        sta     ADB_STATUS
                        lda     #$0A            ; read modes
                        jsr     adbWrite
                        jsr     adbRead
                        sta     zADBMode
                        lda     #$04            ; set bit 0, manual keyboard
                        jsr     adbWrite
                        lda     #1
                        jsr     adbWrite
                        plp
                        longa   on
                        rts

keyboardExit            entry
                        php
                        sei
                        short   m
                        lda     zADBMode
                        and     #1
                        bne     keRestore
                        lda     #$05            ; clear only our mode bit
                        jsr     adbWrite
                        lda     #1
                        jsr     adbWrite
; A release can land between the final TALK and the mode change.
; Consume its pending service request before enabling firmware IRQs.
                        jsr     pollADB
keRestore               lda     zADBStatus
                        sta     ADB_STATUS
                        plp
                        longa   on
                        rts

; Poll only on a service request. With data interrupts off the TALK
; response is two raw key codes. A tap can arrive as a single pair.
readKeys                entry
                        stz     zPressed
                        short   m
                        jsr     pollADB
                        long    m
                        lda     zPressed
                        beq     rkDone
                        bit     #IN_PAUSE
                        bne     rkPause
                        stz     zPaused
rkDone                  clc
                        rts
rkPause                 lda     zPaused
                        bne     rkQuit
                        inc     zPaused
                        clc
                        rts
rkQuit                  sec
                        rts

                        longa   off
pollADB                 lda     ADB_STATUS
                        and     #$20
                        beq     pollDone
                        lda     ADB_DATA
                        and     #$08
                        beq     pollDone
                        lda     #$C2            ; TALK device 2 register 0
                        jsr     adbWrite
                        jsr     adbRead
                        bcs     pollDone
                        jsr     keyEvent
                        jsr     adbRead
                        bcs     pollDone
                        jsr     keyEvent
pollDone                rts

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
                        longa   off

; Bound both waits in case a device doesn't reply. M is 8 bits here.
adbWrite                ldx     #1024
                        pha
awBusy                  lda     ADB_STATUS
                        and     #1
                        beq     awReady
                        dex
                        bne     awBusy
                        pla
                        rts
awReady                 pla
                        sta     ADB_DATA
                        rts
adbRead                 ldx     #1024
arBusy                  lda     ADB_STATUS
                        and     #$20
                        bne     arReady
                        dex
                        bne     arBusy
                        sec
                        rts
arReady                 lda     ADB_DATA
                        clc
                        rts
                        longa   on
                        END
