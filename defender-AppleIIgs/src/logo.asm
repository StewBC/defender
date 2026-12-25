ASSEMBLY                START   INTRO

; The last ten poses can change thousands of words in one refresh.
; mkintro.py writes a separate routine for each pose so we can draw without
; fetching a list of screen offsets. X steps by two for each address in
; logoList.
; Dense logo poses store directly into the shadowed screen bank.
logoPaint               entry
                        phb                                                    ; Save the caller's data bank for the final PLB
                        pea     $0101                                          ; Push two copies of the one-byte bank number
                        plb                                                    ; Pull the first $01 into the data bank register
                        plb                                                    ; Take the other too, leaving the saved bank
                        jmp     (logoList,x)                                   ; Jump to the drawing routine for this pose

; The generated stores use short addresses starting at $2000. Bank $01
; makes that the shadowed screen at $012000. Each routine waits for its
; bands, restores our saved data bank and returns directly to titleRun.
                        copy    src/sprites/logo.asm                           ; Ten addresses followed by the drawing code
                        END
