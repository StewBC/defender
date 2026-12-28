; Actor ownership, spawning and the deferred life cycle. Each slot has one
; owner (free chain, ordered live list, or pending projectile). Links point
; to slots, never to list indices. Detach both ends before freeing a slot.
; Private register convention: a2 = actor, a3 = iterator, a4 = stats,
; a5 = visible tail, d7 = loop. d0-d6/a0-a1 are work registers in run code.
        section code,code

; Imagine a lander holding the address of a human. Removing an unrelated actor
; can shorten the list but must never move that human. Keep the records in a
; fixed pool and move just four-byte pointers when the order changes.
AI_MAX          equ 256                 ; Slots shared by people, enemies and shots
AI_PASSENGERS   equ 10                  ; All ten humans can ride together
AI_WORLD        equ WORLD_W<<16         ; One trip around the planet in 16.16
AI_HALF         equ WORLD_W<<15         ; Half the trip decides the shorter direction
AI_VIEW         equ VIEW_W<<16          ; Width of the visible world in the same units
AI_ONE          equ 65536               ; One logical unit above the fraction bits
A_X             equ 0                   ; World X, also the free link in an unused slot
A_Y             equ 4                   ; Height above the bottom
A_VX            equ 8                   ; Horizontal motion
A_VY            equ 12                  ; Vertical motion
A_TX            equ 16                  ; Horizontal target or private flight data
A_TY            equ 20                  ; Vertical target or private flight data
A_LINK          equ 24                  ; Address of the partner in an abduction
A_ID            equ 28                  ; Type code from api.i
A_STATE         equ 30                  ; Current behaviour within that type
A_ENTRY         equ 32                  ; Ticks left in the arrival effect
A_DEAD          equ 34                  ; Set when removal is due
A_TIMER         equ 36                  ; Timer interpreted by the actor's current state
A_SHOOT         equ 38                  ; Delay before the next shot
A_FRAME         equ 40                  ; Animation step
A_POSE          equ 42                  ; Image to display for that step
A_ANIM          equ 44                  ; Animation countdown
A_DIR           equ 46                  ; Sign of travel or facing
A_WAIT          equ 48                  ; Delay before another search
A_HEIGHT        equ 50                  ; Fall duration for a human
A_LASTX         equ 52                  ; Whole X saved while collecting visible actors
A_LASTY         equ 54                  ; Height saved when a human is drawn
A_SIZE          equ 56                  ; Distance between pool slots

; Mutually exclusive actor-specific fields.

; The bomber does not need a passenger pointer. Its previous vertical
; displacement fits in those same four bytes. The two target longs can
; likewise hold four independent words.
A_STEP          equ A_WAIT              ; Whole units an enemy bullet travels per tick
A_DISTANCE      equ A_HEIGHT            ; Distance the bullet has already travelled
A_AMPL          equ A_TX                ; Height of a bomber's oscillation
A_WAVES         equ A_TX+2              ; Number of waves in the path
A_COS           equ A_TY                ; Phase choice for the wave
A_COLOUR        equ A_TY+2              ; Bomber colour bank, 0, 16 or 32
A_OFFSET        equ A_LINK              ; Previous wave displacement

; A human and lander each have their own state. Selecting a walker reserves
; that human while the lander descends. Only after pickup do the two climb
; together.
H_WALK          equ 1                   ; Free to move on the surface
H_CAUGHT        equ 2                   ; Reserved or riding with the player
H_HOIST         equ 3                   ; Going up with a lander
H_FALL          equ 4                   ; Released in mid-air
LA_SEEK         equ 1                   ; Lander seeking its route
LA_PATROL       equ 2                   ; Patrol and search for a walker
LA_SELECTED     equ 3                   ; Approach the chosen person
LA_CAPTURED     equ 4                   ; Ascend with that person

; Work out how many enemies this player must defeat. Wave one has just
; fifteen. From wave two on, wave n adds n+1 bombers and n-1 pods. Their
; combined contribution is 2n and stops growing at n = 6.
ais_setup:
        movea.l current,a0              ; Player receiving the wave
        moveq   #15,d0                  ; Base population
        clr.l   P_LANDERS(a0)           ; Clear adjacent lander and mutant words at once
        tst.w   P_GROUND(a0)            ; Can landers still find people here?
        beq.s   .mutants                ; No ground, send mutants instead
        move.w  d0,P_LANDERS(a0)        ; Fifteen potential abductors
        bra.s   .enemies
.mutants:
        move.w  d0,P_MUTANTS(a0)        ; Replace the whole group with pursuers
.enemies:
        clr.l   P_BOMBERS(a0)           ; Clear both bomber and pod counts
        clr.w   P_SWARMERS(a0)          ; No pods have split yet
        move.w  P_WAVE(a0),d1           ; Read the player's wave
        cmpi.w  #1,d1                   ; First wave?
        bls.s   .sum                    ; Base population only
        cmpi.w  #6,d1                   ; Reached the difficulty ceiling?
        bls.s   .wave                   ; Use the actual wave
        moveq   #6,d1                   ; Cap the additional groups at wave six
.wave:
        add.w   d1,d0                   ; Add n twice
        add.w   d1,d0                   ; Now the total includes both new groups
        addq.w  #1,d1                   ; n plus one
        move.w  d1,P_BOMBERS(a0)        ; Save the bomber count
        subq.w  #2,d1                   ; Subtract two to get n minus one
        move.w  d1,P_PODS(a0)           ; Save the pod count
.sum:
        move.w  d0,P_REMAINING(a0)      ; Outstanding enemies including those yet to enter
        rts

; Rebuild the lists for one life. Counts in the player's record survive. Until
; a slot is allocated its first long points at the next free slot.
ais_reset:
        bsr     ais_init                ; Ensure flight tables are available
        movea.l current,a0              ; Read this player's remaining groups
        move.l  P_LANDERS(a0),ai_landers  ; One long copies both adjacent population words
        move.w  #240,ai_timeout         ; Start the baiter delay
        clr.w   ai_initialized          ; Place the humans on the first pass
        clr.w   ai_first                ; The first enemy group is still due
        clr.w   ai_count                ; No pointers in the live list
        clr.w   ai_pending              ; No changes waiting for commit
        clr.w   ai_human_end            ; Empty prefix of human actors
        clr.w   ai_carried              ; Nobody aboard yet
        clr.w   scored                  ; Allow the score to blink
        lea     ai_pool,a0              ; Start with slot zero
        move.l  a0,ai_free              ; Head of the free chain
        move.w  #AI_MAX-2,d0            ; 255 links join 256 slots
.next:
        lea     A_SIZE(a0),a1           ; Locate the next slot
        move.l  a1,(a0)                 ; Thread it through the current slot
        movea.l a1,a0                   ; Move along the chain
        dbra    d0,.next                ; Finish just before the last slot
        clr.l   (a0)                    ; Null terminates the list
        rts

; All slots are cleared on allocation, including animation and link fields.
; d0.w type, returns a2 or null with Z set. Preserves d4-d7 and a3-a6.
ai_alloc:
        movea.l ai_free,a2              ; Take the first available slot
        move.l  a2,d1                   ; Set the condition codes from its address
        beq.s   ai_full                 ; Null means the pool is exhausted
        move.l  (a2),ai_free            ; Unlink it before overwriting the next pointer
        movea.l a2,a0                   ; Clear through a copy of the address
        moveq   #0,d1                   ; One register supplies all the zeros
        rept    A_SIZE/4                ; Emit a store for each long
        move.l  d1,(a0)+                ; Clear four bytes and advance
        endr
        move.w  d0,A_ID(a2)             ; Remember the requested actor type
        move.w  #1,A_DIR(a2)            ; Default to facing right
        cmpi.w  #DB_BAITER,d0           ; Does the actor need a random shot timer?
        beq.s   .shoot                  ; Baiters do
        cmpi.w  #DB_MUTANT,d0           ; So do mutants
        beq.s   .shoot
        cmpi.w  #DB_POD,d0              ; Pods need a starting path
        beq.s   .pod                    ; Choose that separately
        cmpi.w  #DB_BOMB,d0             ; Is this a mine?
        bne.s   .ok                     ; Other types can start with zeroed timers
        move.w  #60,A_TIMER(a2)         ; A mine lasts about two seconds
.ok:
        move.l  a2,d0                   ; Return the slot and clear Z on success
        rts
.shoot:
        moveq   #45,d0                  ; Choose a staggered firing delay
        jsr     uniform                 ; Roll 0 through 44
        move.w  d0,A_SHOOT(a2)          ; Keep it in the actor
        bra.s   .ok
.pod:
        bsr     ai_pod_init             ; Initialise the pod's flight
        bra.s   .ok

ai_full:
        move.w  #1,ai_overflow          ; Remember a failed allocation or list operation
        moveq   #0,d0                   ; Return zero with Z set
        rts

; d0 type and d4,d5 absolute coordinates in 16.16.
; Allocate, position and append in one call. A projectile created during an
; actor pass takes a different path because the live iterator is already
; moving.
ai_add:
        bsr     ai_alloc                ; Claim a slot for this type
        beq.s   .out                    ; No position to write on failure
        move.l  d4,d0                   ; Take the requested world X
        bsr     ai_wrap                 ; Bring it back across either seam
        move.l  d0,A_X(a2)              ; Store wrapped X
        move.l  d5,A_Y(a2)              ; Store height
        bsr.s   ai_append               ; Publish it in the live order
        move.l  a2,d0                   ; Return the new slot address
.out:
        rts

ai_append:
        move.w  ai_count,d0             ; Use the old count as insertion index
        addq.w  #1,ai_count             ; Include the arriving actor
        cmpi.w  #DB_HUMAN,A_ID(a2)      ; Do we extend the group of people?
        bne.s   .slot                   ; Other types follow the human prefix
        move.w  ai_count,ai_human_end   ; Record the first index after the humans
.slot:
        add.w   d0,d0                   ; Double the slot index
        add.w   d0,d0                   ; Double again for long pointers
        lea     ai_order,a0             ; Base of the ordered list
        move.l  a2,(a0,d0.w)            ; Append an address, leaving the record in place
        rts

; Pending actions are unique per slot in a tick, so the pool also bounds
; the total number of insertions plus deaths and transformations.
ai_defer:
        move.w  ai_pending,d0           ; Index of the next pending action
        cmpi.w  #AI_MAX,d0              ; Check against pool capacity
        bhs.s   ai_full                 ; Reject an impossible extra entry
        addq.w  #1,ai_pending           ; Count this change
        add.w   d0,d0                   ; Two bytes per word
        add.w   d0,d0                   ; Two words per pointer
        lea     ai_fixups,a0            ; List processed by ai_commit
        move.l  a2,(a0,d0.w)            ; Record which actor needs attention
        rts

; Stable deletion, preserving the relative order of all subsequent actors.
ai_remove:
        lea     ai_order,a0             ; Start at the oldest live pointer
        move.w  ai_count,d0             ; Bound the search by the live count
        subq.w  #1,d0                   ; DBEQ includes zero
.find:
        cmpa.l  (a0)+,a2                ; Compare by address and advance past this entry
        dbeq    d0,.find                ; Stop on equality, otherwise decrement and retry
        bne.s   ai_full                 ; An absent actor indicates inconsistent ownership

; On a match D0 still counts the entries after the one found. For example
; removing B from A,B,C,D leaves two to move. The new count is three, so B's
; zero-based index was 3 - 2 = 1.
        subq.w  #1,ai_count             ; Shorten the live list
        move.w  ai_count,d1             ; New count
        sub.w   d0,d1                   ; Subtract the trailing count to recover the index
        cmp.w   ai_human_end,d1         ; Was it in the prefix searched by landers?
        bhs.s   .skip                   ; No change to that prefix
        subq.w  #1,ai_human_end         ; One fewer entry to search
.skip:
        subq.w  #1,d0                   ; Set up a copy for each following pointer
        bmi.s   .free                   ; The last entry leaves no gap
        lea     -4(a0),a1               ; Write one pointer behind the reader
.copy:
        move.l  (a0)+,(a1)+             ; Slide the next address down
        dbra    d0,.copy                ; Keep the relative processing order
.free:
        clr.w   A_ID(a2)                ; The slot no longer has a live type
        move.l  ai_free,(a2)            ; Link it to the previous free head
        move.l  a2,ai_free              ; Make it available for the next allocation
        rts

; dx and x are bounded to a single seam crossing over one update.
ai_wrap:
        tst.l   d0                      ; Test the fixed-point X
        bmi.s   .left                   ; Negative means we crossed the left seam
        cmpi.l  #AI_WORLD,d0            ; Compare against the far edge
        blo.s   .done                   ; Already inside the world
        subi.l  #AI_WORLD,d0            ; Wrap a rightward crossing
.done:
        rts
.left:
        addi.l  #AI_WORLD,d0            ; Wrap a leftward crossing
        rts

; Shortest signed delta from actor to player. Resolve half-world to left.
ai_dx:
        move.l  world_x,d0              ; Begin at the pilot
        sub.l   A_X(a2),d0              ; Signed distance from this actor
        cmpi.l  #AI_HALF,d0             ; Half a world or farther to the right?
        blt.s   .other                  ; Check the opposite side
        subi.l  #AI_WORLD,d0            ; Take the shorter leftward route, including ties
        rts
.other:
        cmpi.l  #-AI_HALF,d0            ; More than halfway to the left?
        bge.s   .done                   ; Keep an exact negative half
        addi.l  #AI_WORLD,d0            ; Cross the seam to the right instead
.done:
        rts

; Carry means visible, d0 screen x. All actors and camera are wrapped.
ai_visible:
        move.l  A_X(a2),d0              ; Actor's world X
        sub.l   camera,d0               ; Relative to the left of the view
        bpl.s   .right                  ; Keep a positive distance
        addi.l  #AI_WORLD,d0            ; The camera may look through the seam
.right:
        cmpi.l  #AI_VIEW,d0             ; CMP sets carry for unsigned X below the limit
        bhs.s   .out                    ; Outside returns with carry clear
        cmpi.w  #VIEW_H,A_Y(a2)         ; Carry now says Y is in range too
.out:
        rts

; The slice effect stands in for a newly arriving actor. Its countdown keeps
; normal movement and drawing out of the way until the pieces meet.
ai_enter:
        move.w  #22,A_ENTRY(a2)         ; Reserve 22 arrival ticks
        move.w  A_ID(a2),d0             ; Positive type means assembly
        moveq   #22,d1                  ; Match the effect to the countdown
        bra.s   ai_slices               ; Share the coordinate conversion with explosions

; Marking death does not remove the actor immediately. Lasers, bombs and
; ship contacts all use the same list until the next actor pass.
ai_explode:
        move.w  #1,A_DEAD(a2)           ; Flag this actor for later removal
        moveq   #SND_LANDERDIE,d1       ; Default explosion cue
        move.w  A_ID(a2),d0             ; Which type is leaving?
        cmpi.w  #DB_HUMAN,d0            ; Was it a person?
        bne.s   .lander                 ; Otherwise check its possible passenger
        movea.l a2,a0                   ; Pass the human to ai_release
        bsr     ai_release              ; Break the relationship first
        moveq   #SND_LANDERDIE,d1       ; Restore the cue after the call
        bra.s   .cue
.lander:
        cmpi.w  #DB_LANDER,d0           ; Was it a lander?
        bne.s   .bomber
        movea.l A_LINK(a2),a0           ; Follow the link to the chosen human
        move.l  a0,d0                   ; Set flags from the pointer
        beq.s   .cue                    ; Nothing to release
        move.w  A_STATE(a2),-(sp)       ; Remember the state before breaking the link
        bsr     ai_release              ; Free the passenger
        moveq   #SND_LANDERDIE,d1       ; Default to an ordinary explosion
        cmpi.w  #LA_CAPTURED,(sp)+      ; Had the person actually been lifted?
        bne.s   .cue                    ; No falling sound during an approach
        moveq   #SND_HUMANFALL,d1       ; Signal the falling human instead
        bra.s   .cue
.bomber:
        cmpi.w  #DB_BOMBER,d0           ; Check for the mine layer
        bne.s   .cue
        moveq   #SND_BOMBERDIE,d1       ; Bombers have their own sound
.cue:
        tst.w   bomb                    ; Is this part of a smart bomb?
        bne.s   .fx                     ; Use one shared cue after the sweep
        move.w  d1,d0                   ; Pass the chosen cue
        jsr     sound_play              ; Start it now
.fx:
        move.w  A_ID(a2),d0             ; Get the artwork ID again
        neg.w   d0                      ; Negative ID scatters pieces outwards
        moveq   #9,d1                   ; Nine ticks of debris
ai_slices:
        move.l  A_X(a2),d2              ; Start with world X
        sub.l   camera,d2               ; Move into the camera's coordinate system
        bpl.s   .screen                 ; Keep an ordinary screen X
        addi.l  #AI_WORLD,d2            ; Allow for a wrapped view
.screen:
        swap    d2                      ; Expose whole units
        move.w  A_Y(a2),d3              ; Whole height
        jmp     fx_slices               ; Queue the burst or arrival

; Visit one snapshot of the ordered list. The bomb flag suppresses individual
; death sounds while D6 records whether we hit anything at all.
ais_bomb:
        movem.l d6-d7/a2-a3,-(sp)
        moveq   #0,d6                   ; No hit yet
        move.w  ai_count,d7             ; Count the actors
        subq.w  #1,d7                   ; Set up DBRA
        bmi.s   .done                   ; Avoid reading an empty list
        lea     ai_order,a3             ; Begin at the first actor
.loop:
        movea.l (a3)+,a2                ; Next possible victim
        cmpi.w  #DB_HUMAN,A_ID(a2)      ; People and weapons follow the enemy IDs
        bhs.s   .next                   ; Spare them
        bsr     ai_visible              ; Test the actor's centre
        bcc.s   .next                   ; Carry clear means outside the view
        bsr     ai_explode              ; Mark the victim and scatter its image
        moveq   #1,d6                   ; Remember at least one kill
.next:
        dbra    d7,.loop                ; Keep checking the same list
        tst.w   d6                      ; Was the sweep successful?
        beq.s   .done                   ; No explosion sound for an empty sweep
        moveq   #SND_LANDERDIE,d0       ; One cue for the whole screen
        jsr     sound_play              ; Play after all victims have been marked
.done:
        movem.l (sp)+,d6-d7/a2-a3
        rts

; Planet loss changes scheduled groups as well as landers already in play.
ais_mutate:
        movem.l d4-d7/a2-a5,-(sp)
        movea.l current,a4              ; Use this planet's counters
        move.w  ai_count,d7             ; Number already in play
        subq.w  #1,d7                   ; One visit apiece
        bmi.s   .group                  ; Still handle scheduled arrivals if none live
        lea     ai_order,a3             ; Ordered pointers
.loop:
        movea.l (a3)+,a2                ; Next live slot
        cmpi.w  #DB_LANDER,A_ID(a2)     ; Is it a lander?
        bne.s   .next
        bsr     ai_defer                ; Request a type change after this walk
.next:
        dbra    d7,.loop                ; Scan the entire population
.group:
        move.w  ai_landers,d1           ; How many have yet to enter?
        add.w   d1,P_MUTANTS(a4)        ; Transfer the unspawned count to mutants
        sub.w   d1,P_LANDERS(a4)        ; Remove the same number of scheduled landers
        clr.w   ai_landers              ; Cancel future lander groups
        moveq   #DB_MUTANT,d0           ; Create their replacements as mutants
        bsr     ai_group                ; Send in the new group
        bsr     ai_commit               ; Now convert the live landers too
        movem.l (sp)+,d4-d7/a2-a5
        rts

ai_points:
        dc.w    0,0,150,150,200,250,1000,150,0,0,0  ; Points indexed by type, including 1000 for a pod

; The live traversal has ended. It is safe to change the pointer order now.
; Each pending slot tells us what to do through its type and dead flag. D6
; holds the old type even after ai_remove clears it.
ai_commit:
        move.w  ai_pending,d7           ; How many pending changes?
        subq.w  #1,d7                   ; Count backwards while reading forwards
        bmi     .done                   ; Nothing to apply
        lea     ai_fixups,a3            ; Begin with the first request
.loop:
        movea.l (a3)+,a2                ; Read the stable actor address
        move.w  A_ID(a2),d6             ; Keep the type in D6
        cmpi.w  #DB_BOMB,d6             ; Mines and bullets have the highest IDs
        blo.s   .actor                  ; Handle the other actors below
        tst.w   A_DEAD(a2)              ; Did this weapon expire?
        bne.s   .projectile             ; A dead projectile already belongs to the list
        bsr     ai_append               ; A fresh one joins only now
        bra     .next                   ; It will move on a later pass
.projectile:
        bsr     ai_remove               ; Release the expired projectile
        bra     .next
.actor:
        cmpi.w  #DB_HUMAN,d6            ; Human loss?
        bne.s   .lander
        movea.l a2,a0                   ; Pass the human address
        bsr     ai_release              ; Detach any carrier or captor
        subq.w  #1,P_HUMANS(a4)         ; One fewer survivor
        bsr     ai_remove               ; Recycle the slot
        bra     .next                   ; Human loss earns no enemy points
.lander:
        cmpi.w  #DB_LANDER,d6           ; Is this a lander?
        bne.s   .score                  ; Other enemies simply died
        subq.w  #1,P_LANDERS(a4)        ; Both mutation and death remove a lander
        movea.l A_LINK(a2),a0           ; Any person still connected?
        move.l  a0,d0
        beq.s   .mutation               ; Skip the detach for an empty link
        bsr     ai_release              ; Release both ends first
.mutation:
        tst.w   A_DEAD(a2)              ; Did a weapon kill the lander?
        bne.s   .score                  ; Only a kill awards points
        move.w  A_DIR(a2),d6            ; Keep the original facing
        move.l  A_X(a2),d4              ; Save both coordinates before recycling
        move.l  A_Y(a2),d5              ; Height of the new mutant
        bsr     ai_remove               ; Return the old slot
        moveq   #DB_MUTANT,d0           ; Request a pursuer
        bsr     ai_add                  ; Append at the old position
        beq.s   .next                   ; Respect an allocation failure
        move.w  d6,A_DIR(a2)            ; Restore the facing
        moveq   #45,d0                  ; Choose a new shooting delay
        jsr     uniform
        move.w  d0,A_SHOOT(a2)          ; Replace the initial countdown
        addq.w  #1,P_MUTANTS(a4)        ; Account for the change of type
        bra.s   .next                   ; A conversion leaves the total unchanged
.score:
        move.l  A_X(a2),d4              ; Keep the location in case a pod splits
        move.l  A_Y(a2),d5              ; And its height
        bsr     ai_remove               ; Free the dead actor
        move.w  d6,d0                   ; Recover its saved type
        add.w   d0,d0                   ; Two bytes per points entry
        lea     ai_points(pc),a0        ; Find the award table
        move.w  (a0,d0.w),d0            ; Read this type's value
        jsr     game_score              ; Credit the active player
        cmpi.w  #DB_BAITER,d6           ; Baiters are extra pursuers
        beq.s   .next                   ; They do not count towards wave completion
        move.w  #240,ai_timeout         ; Delay the next baiter after progress
        subq.w  #1,P_REMAINING(a4)      ; One fewer target remains
        cmpi.w  #DB_MUTANT,d6           ; Adjust the appropriate type count
        bne.s   .bomber
        subq.w  #1,P_MUTANTS(a4)        ; A mutant is gone
        bra.s   .next
.bomber:
        cmpi.w  #DB_BOMBER,d6           ; Was it a bomber?
        bne.s   .swarmer
        subq.w  #1,P_BOMBERS(a4)        ; One fewer mine layer
        bra.s   .next
.swarmer:
        cmpi.w  #DB_SWARMER,d6          ; Was it a released swarmer?
        bne.s   .pod
        subq.w  #1,P_SWARMERS(a4)       ; Reduce the surviving brood
        bra.s   .next
.pod:
        cmpi.w  #DB_POD,d6              ; Did the shell of a pod break?
        bne.s   .next                   ; Landers were counted above
        subq.w  #1,P_PODS(a4)           ; Consume the pod before creating its contents
        bsr     ai_brood                ; May add eight new targets
.next:
        dbra    d7,.loop                ; Apply the remaining requests in order
        clr.w   ai_pending              ; No pending entries remain
.done:
        rts

; A regular kill always releases eight swarmers. A smart bomb can destroy the
; contents too. Draw the roll in either case to keep later random choices in
; the same order.
ai_brood:
        moveq   #100,d0                 ; One hundred possible rolls
        jsr     uniform
        cmpi.w  #67,d0                  ; Compare with the first release value
        bhs.s   .release                ; 67 through 99 always release the group
        tst.w   bomb                    ; Was this a smart bomb?
        bne.s   .done                   ; With a lower roll the brood is gone
.release:
        moveq   #7,d6                   ; Eight children per pod
.loop:
        moveq   #DB_SWARMER,d0          ; Choose the swarmer type
        bsr     ai_add                  ; All start at the saved pod position
        beq.s   .done                   ; Stop if no slot remains
        moveq   #20,d0                  ; Pick a horizontal scatter component
        jsr     uniform
        subi.w  #10,d0                  ; Centre the range at -10 through 9
        move.w  d0,A_VX(a2)             ; Write whole units into the high word
        moveq   #20,d0                  ; Choose Y independently
        jsr     uniform
        subi.w  #10,d0                  ; Same signed range
        move.w  d0,A_VY(a2)             ; Store vertical motion
        moveq   #120,d0                 ; Stagger the first shots
        jsr     uniform
        addi.w  #22,d0                  ; Minimum delay of 22 ticks
        move.w  d0,A_SHOOT(a2)          ; Store the personal countdown
        addq.w  #1,P_SWARMERS(a4)       ; Track this child for the next turn
        addq.w  #1,P_REMAINING(a4)      ; It must also be killed to clear the wave
        dbra    d6,.loop                ; Fill the rest of the brood
.done:
        rts

; Put the people in first. This leaves their addresses in a contiguous prefix
; of ai_order for lander searches. Enemy groups and the independent baiter
; timer start on later visits.
ai_spawn:
        tst.w   ai_initialized          ; Has this life begun?
        bne.s   .flow                   ; Use the running schedule
        move.w  #1,ai_initialized       ; Only seed the surface once
        move.w  #60,ai_next             ; Wait about two seconds before the first group
        move.w  P_HUMANS(a4),d7         ; Survivors on this player's planet
        subq.w  #1,d7                   ; Count one pass per human
        bmi.s   .done                   ; A barren world needs none
.people:
        move.w  #WORLD_W-9,d0           ; Leave the source game's margin at the right
        jsr     uniform                 ; Choose a whole X
        move.l  d0,d4                   ; Save the location
        swap    d4                      ; Convert to 16.16
        jsr     ground_height           ; D0.W still holds the unscaled X
        subi.w  #16,d0                  ; Begin sixteen units below the ridge
        moveq   #0,d5                   ; Clear the fractional part
        move.w  d0,d5                   ; Take the starting height
        swap    d5                      ; Align the integer word
        moveq   #DB_HUMAN,d0            ; Create a person
        bsr     ai_add                  ; Append at the chosen location
        beq.s   .done                   ; Stop on allocation failure
        moveq   #2,d0                   ; Choose between two directions
        jsr     uniform
        tst.w   d0                      ; Which way?
        bne.s   .forward
        neg.w   A_DIR(a2)               ; Reverse the default rightward step
.forward:
        dbra    d7,.people              ; Place the other survivors
.done:
        rts
.flow:
        subq.w  #1,ai_next              ; Is another group due?
        bpl     .baiter                 ; Still check for a baiter while waiting
        clr.w   ai_inbound              ; No visible arrival reported yet
        tst.w   ai_first                ; Has the first group already arrived?
        bne.s   .landers                ; Later groups contain just landers
        move.w  #1,ai_first             ; Mark the first group sent
        moveq   #DB_MUTANT,d0           ; Start with mutants
        move.w  ai_mutants,d1           ; Use the saved count
        bsr     ai_group                ; Position that group
        move.w  P_BOMBERS(a4),d7        ; Any bombers left?
        beq.s   .pods
        bsr     ai_bombers              ; Lay out their formation separately
.pods:
        moveq   #DB_POD,d0              ; Now the pods
        move.w  P_PODS(a4),d1           ; Number of intact pods
        bsr     ai_group                ; Find clear locations
        moveq   #DB_SWARMER,d0          ; Recreate surviving swarmers
        move.w  P_SWARMERS(a4),d1       ; Use the count saved for this turn
        bsr     ai_group                ; Give them starting positions
.landers:
        move.w  ai_landers,d1           ; Landers still waiting
        beq.s   .audio                  ; Skip an empty batch
        cmpi.w  #5,d1                   ; At most five at once
        bls.s   .available              ; Use the remaining smaller group
        moveq   #5,d1                   ; Otherwise take five
.available:
        sub.w   d1,ai_landers           ; Remove just this batch from the schedule
        move.w  #240,ai_timeout         ; Give the player time before a baiter
        moveq   #DB_LANDER,d0           ; Select landers
        bsr     ai_group                ; Place the batch
.audio:
        tst.w   ai_inbound              ; Did any arrive on screen?
        beq.s   .delay                  ; No warning for distant groups
        moveq   #SND_INBOUND,d0         ; Choose the arrival cue
        jsr     sound_play              ; One warning covers the group
.delay:
        move.w  #240,ai_next            ; Set the next group interval
.baiter:
        subq.w  #1,ai_timeout           ; Advance the separate baiter countdown
        bpl.s   .return                 ; No pursuit yet
        move.w  #240,ai_timeout         ; Reload for another quiet interval
        move.l  #384*AI_ONE,d4          ; Half a view ahead
        tst.w   direction               ; Check the ship's nose
        bpl.s   .right                  ; Keep the positive offset
        neg.l   d4                      ; Place it to the left instead
.right:
        add.l   world_x,d4              ; Measure from the ship's world X
        move.l  player_y,d5             ; Start at the player's height
        addi.l  #120*AI_ONE,d5          ; Put the baiter 120 units higher
        moveq   #DB_BAITER,d0           ; Choose the pursuer
        bsr     ai_add                  ; Insert and wrap its X
        beq.s   .return                 ; Do not animate a missing slot
        bra     ai_enter                ; Give the new baiter an arrival effect
.return:
        rts

; D0 names the group and D1 tells how many to place. Choose a height once for
; the type. Then try random X positions until each new box clears the ship and
; every existing actor. These tests use the original game's unscaled spawn
; box.
; Match the unscaled lower-left spawn rectangle against the inflated ship
; and each full-sized actor. These tests intentionally do not wrap.
ai_group:
        move.w  d1,d7                   ; Number to create
        subq.w  #1,d7                   ; Count down through zero
        bmi     .done                   ; Return for a group of zero
        move.w  d0,d6                   ; Keep the requested type
        moveq   #7,d4                   ; Default box width
        moveq   #8,d5                   ; Default height
        cmpi.w  #DB_POD,d6              ; Does this group contain pods?
        bne.s   .swarm
        moveq   #7,d5                   ; Pods are seven units high
.swarm:
        cmpi.w  #DB_SWARMER,d6          ; Swarmers use a smaller rectangle
        bne.s   .safe
        moveq   #5,d4                   ; Five wide
        moveq   #4,d5                   ; Four high
.safe:
        move.w  #WORLD_W,d0             ; Start with the whole world
        sub.w   d4,d0                   ; Leave three widths at the right edge
        sub.w   d4,d0
        sub.w   d4,d0
        move.w  d0,ai_limit             ; Exclusive upper limit for random X
        swap    d4                      ; Put width above the fraction
        clr.w   d4                      ; Zero the fractional word
        move.l  d4,ai_width             ; Reuse the width on every attempt
        move.w  d5,d0                   ; Take height in whole units
        mulu    #6,d0                   ; Leave six heights from the top of the field
        neg.w   d0                      ; Turn that into a downward offset
        addi.w  #FIELD_H,d0             ; Lower edge of the spawn box
        swap    d0                      ; Convert it to 16.16
        swap    d5                      ; Align the height with the lower edge
        clr.w   d5                      ; Clear fractional bits
        add.l   d0,d5                   ; Add one height to reach the upper edge
        move.l  d5,ai_top               ; Save that upper edge
        move.l  d0,d5                   ; D5 keeps the bottom for all candidates

; Enlarge the pilot's box in the direction of flight. Half of 225 units on
; either side gives the basic horizontal margin. Then add sixteen ticks of
; travel on the side the pilot faces.
        move.l  world_x,d0              ; Centre the exclusion on the pilot
        move.l  d0,d1                   ; Copy for the other edge
        subi.l  #225*32768,d0           ; 112.5 units to the left
        addi.l  #225*32768,d1           ; Same distance to the right
        move.l  velocity,d2             ; Read the current velocity
        bpl.s   .speed                  ; Positive speed already gives the magnitude
        neg.l   d2                      ; Make a leftward speed positive
.speed:
        lsl.l   #4,d2                   ; Multiply by sixteen
        tst.w   direction               ; Which way is the pilot facing?
        bmi.s   .left                   ; Extend only that side
        add.l   d2,d1                   ; Move the right boundary outwards
        bra.s   .height
.left:
        sub.l   d2,d0                   ; Move the left boundary outwards
.height:
        move.l  player_y,d2             ; Centre the vertical check on the ship
        move.l  d2,d3                   ; Keep both ends
        addi.l  #45*AI_ONE,d2           ; Upper edge of the protected area
        subi.l  #45*AI_ONE,d3           ; Lower edge
        cmp.l   d5,d2                   ; Does the ship reach the spawn band?
        ble.s   .off                    ; Entirely below it
        cmp.l   ai_top,d3               ; Check the opposite end
        blt.s   .store                  ; Keep the exclusion if heights overlap
.off:
        moveq   #0,d1                   ; A right boundary of zero excludes no candidate
.store:
        move.l  d0,ai_safe_left         ; Remember the left limit
        move.l  d1,ai_safe_right        ; And the right
.loop:
        move.w  d6,d0                   ; Recover the group type
        bsr     ai_alloc                ; Claim a slot once per actor
        beq     .done                   ; Stop if full
.retry:
        move.w  ai_limit,d0             ; Start another attempt with this same slot
        jsr     uniform                 ; Try a new whole X
        swap    d0                      ; Convert to 16.16
        move.l  d0,d4                   ; Left edge of the proposed box
        add.l   ai_width,d0             ; Add the unscaled width
        move.l  d0,ai_right             ; Save its right edge
        cmp.l   ai_safe_left,d0         ; Ends before the protected area?
        ble.s   .clear                  ; Yes, now check other actors
        cmp.l   ai_safe_right,d4        ; Otherwise does it start before the far edge?
        blt.s   .retry                  ; That overlaps the ship, so try again
.clear:
        move.w  ai_count,d3             ; Number already in play
        subq.w  #1,d3                   ; Set up the search
        bmi.s   .accept                 ; No existing actors to test
        lea     ai_order,a3             ; Walk the live pointers
        move.l  a2,a5                   ; Keep the new slot while A2 visits neighbours
        move.l  d4,d2                   ; Copy the proposed X
        swap    d2                      ; Bring whole units down for a cheap distance test
.search:
        movea.l (a3)+,a2                ; Read the next neighbour
        move.w  A_X(a2),d0              ; Take its integer X
        sub.w   d2,d0                   ; Signed separation
        addi.w  #32,d0                  ; Bias -32 through 32 into 0 through 64
        cmpi.w  #64,d0                  ; Test the whole interval at once
        bhi.s   .skip                   ; Skip distant centres
        movem.l d2-d3,-(sp)
        bsr     ai_box                  ; D2 and D3 are saved while we compute full bounds
        cmp.l   ai_right,d0             ; Neighbour's left against proposed right
        bge.s   .miss                   ; Separated on the right
        cmp.l   d4,d2                   ; Neighbour's right against proposed left
        ble.s   .miss                   ; Separated on the left
        cmp.l   ai_top,d1               ; Neighbour's bottom against proposed top
        bge.s   .miss                   ; Separated above
        cmp.l   d5,d3                   ; Neighbour's top against proposed bottom
        ble.s   .miss                   ; Separated below
        addq.l  #8,sp                   ; Overlap, so discard the two saved longs
        movea.l a5,a2                   ; Recover the unplaced slot
        bra.s   .retry                  ; Restart the whole search at a new X
.miss:
        movem.l (sp)+,d2-d3
.skip:
        dbra    d3,.search              ; Continue after restoring the loop registers
        movea.l a5,a2                   ; Return to the waiting actor
.accept:
        move.l  d4,A_X(a2)              ; Commit the accepted X
        move.l  d5,A_Y(a2)              ; Use the group's chosen height
        bsr     ai_append               ; Now other candidates can see it
        bsr     ai_enter                ; Start its assembly effect
        bsr     ai_visible              ; Is the arrival in the current view?
        bcc.s   .next                   ; No warning for this actor
        move.w  #1,ai_inbound           ; Request one sound for the batch
.next:
        dbra    d7,.loop                ; Find room for the next member
.done:
        rts

; One pass moves the actors. A second queues the visible images. Only then do
; we insert projectiles, change types and release slots. Off-screen actors
; still run their behaviour.
ais_run:
        movem.l d4-d7/a2-a5,-(sp)
        movea.l current,a4              ; Keep the active stats available throughout
        bsr     ai_spawn                ; Add arrivals before taking the count
        ; Compute the common walking and animation phases just once.
        move.l  frame,d0                ; Use the shared animation clock
        cmpi.l  #30*65536,d0            ; Can a 16-bit quotient hold frame / 30?
        blo.s   .phase                  ; Take the short path while it fits
        move.l  d0,d1                   ; For long games reduce the high word first
        swap    d1                      ; Expose the upper half
        andi.l  #65535,d1               ; Prepare an unsigned dividend
        divu    #30,d1                  ; Remainder above the quotient
        clr.w   d1                      ; Discard the quotient
        move.w  d0,d1                   ; Bring down the original low word
        move.l  d1,d0                   ; Same remainder, smaller dividend
.phase:
        divu    #30,d0                  ; Find frame modulo 30
        swap    d0                      ; Bring the remainder down
        andi.l  #65535,d0               ; Keep only the phase from 0 through 29
        move.l  d0,d1                   ; Both 3 and 10 divide 30 exactly
        divu    #3,d1                   ; Compute the shorter animation cycle
        swap    d1                      ; Extract its remainder
        move.w  d1,ai_mod3              ; Share with every actor
        divu    #10,d0                  ; Find the ten-frame cycle too
        swap    d0
        move.w  d0,ai_mod10             ; Store the common phase
        move.w  ai_count,d7             ; Snapshot the live count
        subq.w  #1,d7                   ; Set the pass length
        bmi.s   .commit                 ; Even an empty list can have pending work
        lea     ai_order,a3             ; Read the stable order
        lea     ai_seen,a5              ; Build a separate list of visible actors
.loop:
        movea.l (a3)+,a2                ; Follow a pointer to the actual slot
        tst.l   A_ENTRY(a2)             ; One long tests adjacent entry and death flags
        bne.s   .inactive               ; Do not run ordinary behaviour for either
        move.l  A_ID(a2),d0             ; Read type and state together
        cmpi.l  #DB_SWARMER*65536+1,d0  ; Swarmer in pursuit state one?
        beq.s   .hunt                   ; Send the common chase case straight to its handler
        swap    d0                      ; Bring the type down
        add.w   d0,d0                   ; Two bytes per table entry
        move.w  .table-4(pc,d0.w),d0    ; Subtract four because the first type is 2
        jsr     .table(pc,d0.w)         ; Call that type's update
.visible:
        ; Carry reports visibility and d0 contains the screen X.
        bcc.s   .next                   ; Skip drawing when carry is clear
        swap    d0                      ; Get whole screen units
        move.w  d0,A_LASTX(a2)          ; Save X while it is still available
        move.l  a2,(a5)+                ; Append the actor's address
.next:
        dbra    d7,.loop                ; Finish the original list
        bsr.s   ai_draw                 ; Queue images at their final positions
.commit:
        bsr     ai_commit               ; Apply deferred changes
        movem.l (sp)+,d4-d7/a2-a5
        rts
.hunt:
        bsr     ai_hunter               ; Pursuit has its own fast path
        bra.s   .visible                ; Use its normal visibility result
.inactive:
        tst.w   A_ENTRY(a2)             ; Still arriving?
        beq.s   .dead                   ; Otherwise the death flag was set
        subq.w  #1,A_ENTRY(a2)          ; Count down while the arrival effect runs
        bra.s   .next                   ; Leave it out of the sprite queue
.dead:
        bsr     ai_defer                ; Request removal after the walk
        bra.s   .next
.table:
        dc.w    ai_lander-.table,ai_mutant-.table,ai_baiter-.table  ; Types 2 through 4
        dc.w    ai_bomber-.table,ai_pod-.table,ai_scatter-.table  ; Types 5 through 7, with new swarmers scattering
        dc.w    ai_human-.table,ai_bomb-.table,ai_bullet-.table  ; People, mines and bullets

; A lander can move a person who has already been queued this tick.
; Cache only projected X until the whole list has finished moving.
ai_draw:
        lea     ai_seen,a3              ; Start reading collected addresses
        cmpa.l  a5,a3                   ; Does the first pointer already equal the end?
        beq.s   .done                   ; No visible actors
.loop:
        movea.l (a3)+,a2                ; Next actor to draw
        move.w  A_ID(a2),d0             ; Art ID
        move.w  A_POSE(a2),d1           ; Animation pose
        move.w  A_LASTX(a2),d2          ; X recorded by the movement pass
        move.w  A_Y(a2),d3              ; Read Y now in case another actor moved it
        cmpi.w  #DB_BOMBER,d0           ; Is this a rolling bomber?
        beq.s   .roll                   ; Apply its changing pivot
        cmpi.w  #DB_HUMAN,d0            ; Human in view?
        bne.s   .dir
        move.w  d3,A_LASTY(a2)          ; Keep the last drawn height for later feedback
.dir:
        tst.w   A_DIR(a2)               ; Which way is it facing?
        bpl.s   .sprite                 ; Use ordinary art to the right
        neg.w   d0                      ; Select mirrored art
.sprite:
        jsr     sprite                  ; Queue the image
        cmpa.l  a5,a3                   ; Have we reached the write pointer?
        bne.s   .loop
.done:
        rts
.roll:
        move.w  A_FRAME(a2),d4          ; Bomber's step in a sixteen-frame roll
        move.b  ai_roll_x(pc,d4.w),d5   ; Read signed horizontal adjustment
        ext.w   d5                      ; Extend byte sign into the word
        add.w   d5,d2                   ; Shift the centre horizontally
        move.b  ai_roll_y(pc,d4.w),d5   ; Read the matching vertical adjustment
        ext.w   d5                      ; Preserve negative offsets
        add.w   d5,d3                   ; Shift vertically too
        bra.s   .sprite                 ; Queue using the adjusted centre

; WCBomber's 16 pivots, relative to the normal sprite centre. The two
; tables are also used for the collision adjustment.
ai_roll_x:
        dc.b    3,3,3,3,3,0,-3,-3,-3,-3,-3,-3,-3,-3,0,3  ; Horizontal pivot correction for each step
ai_roll_y:
        dc.b    3,0,-3,-3,-3,-3,-3,-3,-3,-3,0,3,3,3,3,3  ; Vertical correction in the same order
        even

; The camera can jump halfway around the planet. Rebuild visibility from the
; new location without flying the actors through a normal step. Arrival
; countdowns still run while the ship comes together.
ais_hyper:
        movem.l d4-d7/a2-a5,-(sp)
        lea     ai_order,a3             ; Walk the existing actors
        lea     ai_seen,a5              ; Collect a fresh visible list
        move.w  ai_count,d7             ; Total before the jump
        subq.w  #1,d7                   ; Set up the pass
        bmi.s   .done                   ; Nothing to show
.loop:
        movea.l (a3)+,a2                ; Next actor
        tst.w   A_ENTRY(a2)             ; Is its assembly still under way?
        beq.s   .check                  ; Completed actors can be tested
        subq.w  #1,A_ENTRY(a2)          ; Age an arrival
        bra.s   .next                   ; Leave it to the slice effect
.check:
        bsr     ai_visible              ; Test against the new view
        bcc.s   .next                   ; Skip actors beyond it
        swap    d0                      ; Convert projected X to whole units
        move.w  d0,A_LASTX(a2)          ; Save the drawing coordinate
        move.l  a2,(a5)+                ; Remember this visible slot
.next:
        dbra    d7,.loop                ; Continue through the population
        bsr     ai_draw                 ; Use the ordinary sprite pass
.done:
        movem.l (sp)+,d4-d7/a2-a5
        rts

; The scanner covers the whole world, so walk ai_order again instead of
; reusing the visible list. Most actors need only two coordinates and a fixed
; ink.
ais_scanner:
        movem.l d6-d7/a2-a5,-(sp)
        move.w  ai_count,d7             ; All live entries
        beq.s   .done                   ; No symbols to add
        lea     ai_order,a3             ; Start of the complete list
        lea     mapInk,a4               ; Fixed ink by ID
        movea.l nextMark,a5             ; Append after any marks already queued
        ; Reserve once for the whole batch. Projectiles need no marker,
        ; so this is a conservative bound even at the full 256 actors.
        move.w  d7,d0                   ; Compute space needed for every actor
        add.w   d0,d0                   ; Twice the count
        add.w   d7,d0                   ; Three times the count
        add.w   d0,d0                   ; Six bytes per mark
        lea     (a5,d0.w),a0            ; Where would the last write finish?
        cmpa.l  #marksEnd,a0            ; Compare with the queue limit
        bhi.s   .slow                   ; Use individual checked calls if space is tight
        moveq   #(1<<DB_POD)+(1<<DB_MUTANT),d6  ; Flag the two IDs whose colours can change
        bra.s   .start                  ; Other IDs can use the direct stores
.slow:
        moveq   #-1,d6                  ; Force every ID through the checked path
.start:
        moveq   #0,d1                   ; Zero-extend colour bytes
        subq.w  #1,d7                   ; One pass per live pointer
.loop:
        movea.l (a3)+,a2                ; Next actor
        move.w  A_ID(a2),d0             ; Get its type
        cmpi.w  #DB_HUMAN,d0            ; Last type with a marker
        bhi.s   .next                   ; Omit weapons
        btst    d0,d6                   ; Is the type flagged in D6?
        bne.s   .dynamic                ; Use the common mark routine
        move.w  A_X(a2),(a5)+           ; Whole world X
        move.w  A_Y(a2),(a5)+           ; Whole height
        move.b  (a4,d0.w),d1            ; Look up the fixed ink
        move.w  d1,(a5)+                ; Store the final marker word
.next:
        dbra    d7,.loop                ; Continue in simulation order
        move.l  a5,nextMark             ; Publish the new end
.done:
        movem.l (sp)+,d6-d7/a2-a5
        rts
.dynamic:
        ; Pods and mutants animate on the scanner. Keep their visual RNG
        ; and alternating colours in the same order as the individual calls.
        move.l  a5,nextMark             ; Expose any preceding direct writes to mark
        move.w  A_POSE(a2),d1           ; Supply the pose
        move.w  A_X(a2),d2              ; Pass whole X
        move.w  A_Y(a2),d3              ; And whole Y
        jsr     mark                    ; Select the ink and append a checked mark
        movea.l nextMark,a5             ; Recover the possibly advanced pointer
        moveq   #0,d1                   ; Clear the high byte for the next fixed ink
        bra.s   .next                   ; Resume the list

        include "src/aiHumans.i"
        include "src/aiFlight.i"
        include "src/aiCombat.i"

        section vars,bss
ai_count:       ds.w    1               ; Live pointers in ai_order
ai_pending:     ds.w    1               ; Deferred actions to process
ai_carried:     ds.w    1               ; People riding beneath the ship
ai_human_end:   ds.w    1               ; First position beyond the human prefix
ai_overflow:    ds.w    1               ; Latched failed allocation or list check
ai_landers:     ds.w    1               ; Landers waiting for a group
ai_mutants:     ds.w    1               ; Adjacent word copied with the lander count
ai_next:        ds.w    1               ; Delay to next arrival group
ai_timeout:     ds.w    1               ; Delay before the next baiter
ai_initialized: ds.w    1               ; People placed this life
ai_first:       ds.w    1               ; Initial enemy groups sent
ai_inbound:     ds.w    1               ; Batch needs a warning sound
ai_mod3:        ds.w    1               ; Shared frame remainder for three-step timing
ai_mod10:       ds.w    1               ; Shared remainder for walking
ai_limit:       ds.w    1               ; Exclusive X bound for this group
ai_safe_left:   ds.l    1               ; Left edge of the protected ship area
ai_safe_right:  ds.l    1               ; Right edge
ai_width:       ds.l    1               ; Spawn rectangle width
ai_right:       ds.l    1               ; Proposed right edge
ai_top:         ds.l    1               ; Common top of the group
ai_free:        ds.l    1               ; First unused slot or null
ai_cargo:       ds.l    AI_PASSENGERS   ; Pointers to passengers
ai_pool:        ds.b    A_SIZE*AI_MAX   ; Stable actor storage
ai_order:       ds.l    AI_MAX          ; Ordered pointers, movable without moving actors
ai_fixups:      ds.l    AI_MAX          ; Slots waiting for ai_commit
ai_seen:        ds.l    AI_MAX          ; Visible subset for ai_draw
ai_tables_ready: ds.w   1               ; Build pursuit tables only once
ai_tables:       ds.b   40960           ; Space for fixed-point flight products
