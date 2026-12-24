ASSEMBLY                START   INTRO
; Dense logo poses store directly into the shadowed screen bank.
logoPaint               entry
                        phb
                        pea     $0101
                        plb
                        plb
                        jmp     (logoList,x)

                        copy    src/sprites/logo.asm
                        END
