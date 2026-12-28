; Kickstart enters here just past the disk header and checksum supplied
; by the disk builder. A6 already points at Exec. Return the address of
; the DOS initializer in A0 so Kickstart can start DOS, which in turn
; reads S/Startup-Sequence and launches the game.
        lea     dos(pc),a1              ; Address the name relative to this code wherever it loaded
        jsr     -96(a6)                 ; Exec FindResident looks up the ROM module by name
        tst.l   d0                      ; D0 is a pointer to its Resident structure
        bne.s   found                   ; A nonzero pointer gives us an entry point
        moveq   #-1,d0                  ; Report boot failure if DOS is missing
        rts
found:
        move.l  d0,a1                   ; Use an address register to read the structure
        move.l  22(a1),a0               ; rt_Init points at the DOS startup routine
        moveq   #0,d0                   ; Zero tells Kickstart to use the address in A0
        rts
dos:    dc.b    "dos.library",0         ; Terminate the search name with a zero byte
