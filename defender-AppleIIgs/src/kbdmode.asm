; Link after CLIPTABLE to keep the gameplay code at its tested addresses.
; The firmware can spend several refreshes handling an unclaimed SRQ.
; Use one explicit TALK reader and silence only this keyboard's requests.
                        copy    src/globals.asm
KEYBOARDMODE            START

; Keep register 3 probes out of the normal keyboard packet buffer.
takeKeyboard            entry
                        jsr     readReg3
                        bcs     tkFailed
                        lda     register3
                        sta     savedReg
                        jsr     takeDevice
                        bcs     tkUndo
                        jsr     readReg3
                        bcs     tkUndo
                        jsr     checkManual
                        bcc     tkReturn
tkUndo                  jsr     restoreKeyboard
tkFailed                sec
tkReturn                rts

; The second Esc is consumed before a new request is issued. Defer
; unloading for any outstanding callback, including an exit on init error.
restoreKeyboard         entry
rkDrain                 lda     adbPending
                        and     #255
                        beq     rkIdle
                        jsr     nextRaster
                        bra     rkDrain
rkIdle                  jsr     drainReg
                        lda     #15
                        sta     restoreTries
rkTry                   jsr     handBack
                        bcc     rkReturn
                        jsr     nextRaster
                        dec     restoreTries
                        bne     rkTry
                        sec
rkReturn                rts

drainReg                lda     regPending
                        beq     drDone
                        jsr     nextRaster
                        bra     drainReg
drDone                  rts

savedReg                entry
                        dc      i2'0'
playReg                 entry
                        dc      i2'0'
register3               entry
                        dc      i2'0'
regPending              dc      i2'0'
regRetries              ds      2
wrapCount               ds      2
lastLine                ds      2


takeDevice              lda     savedReg
                        cmp     #$FFFF
                        beq     ptUnknown
                        lda     adbTalk
                        and     #15
                        sta     keyAddress
                        lda     adbMode
                        and     #1
                        bne     ptManual
                        inc     modeChanged
                        lda     #0
                        jsr     kiResume        ; set manual bit only
                        bcs     ptDone
ptManual                lda     savedReg
                        and     #$2000
                        beq     ptOK
                        inc     restoreSRQ
                        lda     #1
                        jsr     kiResume        ; SendInfo disableSRQ ($7x)
                        bcs     ptDone
                        jsr     settleADB
ptOK                    clc
ptDone                  rts
ptUnknown               lda     #$F001
                        sec
                        rts
settleADB               lda     #2
                        jmp     waitRaster

; Verify the takeover before starting the game.
; Register 3 bits 8..11 change on TALK. Check SR enable and handler ID.
checkManual             lda     register3
                        sta     playReg
                        cmp     #$FFFF
                        beq     pcMissing
                        bit     #$2000
                        bne     pcOn
                        eor     savedReg
                        and     #255
                        bne     pcHandler
                        jsr     getMode
                        bcs     pcDone
                        lda     modeReadback
                        and     #1
                        beq     pcMode
                        clc
pcDone                  rts
pcMissing               lda     #$F004
                        sec
                        rts
pcOn                    lda     #$F005
                        sec
                        rts
pcHandler               lda     #$F006
                        sec
                        rts
pcMode                  lda     #$F007
                        sec
                        rts
getMode                 pea     1
                        pea     modeReadback|-16
                        pea     modeReadback
                        pea     $0A
                        ldx     #$0A09
                        jsl     TOOLBOXROM
                        rts

; Foreground only, with interrupts enabled and the game request drained.
; Restore automatic polling first if we took it over. The manual entry
; case keeps its existing system owner. Do not blindly issue enableSRQ.
handBack                lda     modeChanged
                        beq     prEnable
                        jsr     clearManual
                        bcs     psReturn
                        jsr     getMode
                        bcs     psReturn
                        lda     modeReadback
                        eor     adbMode
                        and     #1
                        bne     psWrongMode
                        stz     modeChanged
prEnable                lda     restoreSRQ
                        beq     psGood
                        jsr     ensureOwner
                        bcs     psReturn
                        lda     #$50
                        jsr     keyboardSRQ
                        php
                        pha
                        jsr     settleADB
                        jsr     releaseOwner
                        pla
                        plp
                        bcs     psReturn
                        jsr     readReg3
                        bcs     psReturn
                        lda     register3
                        cmp     #$FFFF
                        beq     psEmpty
                        eor     savedReg
                        bit     #$2000
                        bne     psOff
                        stz     restoreSRQ
psGood                  clc
psReturn                rts
psWrongMode             lda     #$F002
                        sec
                        rts
psOff                   lda     #$F003
                        sec
                        rts
psEmpty                 lda     #$F004
                        sec
                        rts

; Apple requires SRQPoll before enableSRQ. Inspect the ROM 01/03
; service request list. A matching entry is already sufficient.
; Where absent, register only for the handoff, after gameplay has ended.
ensureOwner             lda     >$E10FD8
                        and     #255
                        cmp     #17
                        bcs     pgBad
                        asl     a
                        asl     a
                        tax
                        beq     pgAdd
pgLoop                  lda     >$E11546,x
                        and     #255
                        cmp     keyAddress
                        beq     pgOK
                        dex
                        dex
                        dex
                        dex
                        bne     pgLoop
pgAdd                   pea     duringHandoff|-16
                        pea     duringHandoff
                        lda     keyAddress
                        pha
                        ldx     #$1409
                        jsl     TOOLBOXROM
                        bcs     pgReturn
                        inc     ownEntry
pgOK                    clc
pgReturn                rts
pgBad                   lda     #$F008
                        sec
                        rts
duringHandoff           clc
                        rtl

; Keep the callback resident until the Toolbox releases our entry.
; Never delete another owner's entry, even when it is also the keyboard.
releaseOwner            lda     ownEntry
                        beq     pmEnd
pmAgain                 lda     keyAddress
                        pha
                        ldx     #$1509
                        jsl     TOOLBOXROM
                        bcc     pmDone
                        jsr     nextRaster
                        bra     pmAgain
pmDone                  stz     ownEntry
pmEnd                   rts

restoreTries            dc      i2'0'
modeChanged             dc      i2'0'
modeReadback            dc      i2'0'
keyAddress              dc      i2'0'
restoreSRQ              dc      i2'0'
ownEntry                entry
                        dc      i2'0'


readReg3                lda     #10
                        sta     regRetries
orAgain                 lda     #$FFFF
                        sta     register3
                        inc     regPending
                        pea     regCallback|-16
                        pea     regCallback
                        lda     adbTalk
                        ora     #$30
                        pha
                        ldx     #$0D09
                        jsl     TOOLBOXROM
                        bcc     orWait
                        cmp     #$0982
                        bne     orFault
                        stz     regPending
                        jsr     nextRaster
                        dec     regRetries
                        bne     orAgain
                        lda     #$0982
orFault                 pha
                        jsr     drainReg
                        pla
                        sec
                        rts
orWait                  jsr     drainReg
                        clc
                        rts

                        longa   off
                        longi   off
regCallback             phd
                        tsc
                        tcd
                        lda     [6]
                        beq     orEmpty
                        ldy     #1
                        lda     [6],y
                        sta     >register3+1
                        iny
                        lda     [6],y
                        sta     >register3
orEmpty                 lda     #0
                        sta     >regPending
                        pld
                        clc
                        rtl
                        longa   on
                        longi   on

waitRaster              sta     wrapCount
owNext                  jsr     nextRaster
                        dec     wrapCount
                        bne     owNext
                        rts
nextRaster              jsr     screenRaster
                        sta     lastLine
otNext                  jsr     screenRaster
                        cmp     lastLine
                        sta     lastLine
                        bcs     otNext
                        rts

                        END
