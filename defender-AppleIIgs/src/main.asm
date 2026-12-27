; GS/OS starts us here. Keep its data bank on the stack for the whole game.
; That leaves the 65816 free to use short addresses for our own tables and
; long addresses for the display in bank $01.
                        copy    src/globals.asm                                ; Bring in the shared addresses and offsets
                        mcopy   src/macros.asm                                 ; Make the Toolbox and register macros available

MAIN                    START                                                  ; Begin the main code segment

                        using   VARIABLES                                      ; Let Orca/M resolve labels in the data segment

gameStart               entry                                                  ; Startup address for the boot floppy
main                    phb                                                    ; Save the caller's data bank
                        phk                                                    ; Push the bank our code is running in
                        plb                                                    ; Pull it into the data bank register
                        long    m                                              ; Use a 16-bit accumulator
                        lda     #$E1                                           ; Select the Super Hi-Res display
                        sta     SHR                                            ; Write the IIgs video mode register at $C029
                        jsr     mainInit                                       ; Clear our work area and start the Tool Locator
                        jsr     screenInit                                     ; Set up shadowing, screen rows and colours
                        jsr     gameRun                                        ; Run the title and games until it's time to quit

                        short   m                                              ; Change just one byte on the way out
                        lda     #$41                                           ; Return to the normal display mode
                        sta     SHR                                            ; Switch out of Super Hi-Res
                        long    m                                              ; Resume word operations before the Toolbox call

                        ~TLShutDown                                            ; Balance the startup call below
                        plb                                                    ; Give GS/OS its data bank back
                        _quitgs quitParms                                      ; Pass the address of our Quit parameter block

quitParms               dc      h'00000000'                                    ; No parameters, return control to GS/OS

; The direct page is a 256-byte work area. With A set to 16 bits, STZ clears
; a pair of bytes each time. The loop stops when X reaches zero, leaving the
; first scratch word alone.
mainInit                entry
                        ldx     #$FE                                           ; Last word starts at byte 254
miClear                 stz     $00,x                                          ; Clear bytes X and X+1 relative to direct page
                        dex
                        dex                                                    ; Back up by one word
                        bne     miClear                                        ; Stop at zero, leaving bytes 0 and 1 alone
                        ~TLStartUp                                             ; Start the Tool Locator before using other tools
                        rts

                        END
