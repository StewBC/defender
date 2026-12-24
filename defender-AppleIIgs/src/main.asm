                        copy    src/globals.asm
                        mcopy   src/macros.asm

MAIN                    START

                        using   VARIABLES

main                    phb
                        phk
                        plb
                        long    m
                        lda     #$E1
                        sta     SHR
                        jsr     mainInit
                        jsr     screenInit
                        jsr     proofRun

                        short   m
                        lda     #$41
                        sta     SHR
                        long    m

                        ~TLShutDown
                        plb
                        _quitgs quitParms

quitParms               dc      h'00000000'

mainInit                entry
                        ldx     #$FE
miClear                 stz     $00,x
                        dex
                        dex
                        bne     miClear
                        ~TLStartUp
                        rts

                        END
