; Combat ties together the rules that can change on the same update. A laser
; can free a human, a ram can earn an extra ship and the last enemy can die
; at the same time as the player. The order matters.
                        copy    src/globals.asm
                        mcopy   src/macros.asm

COMBAT                  START
                        using   VARIABLES                                      ; Actor tables and saved turns
                        using   GAMEDATA                                       ; Shared game data

; A = points for one event. Keep X, Y and the caller's scratch
; intact, including inside the smart bomb and laser scans. Award
; immediately so the same update can still charge a life for a ram.
; A score needs two words. Add to the low word first. If 65530 points
; becomes 65630, the low word reads 94 and carry tells us to add 1 to the
; high word.
addScore                entry
                        pha                                                    ; Keep the points while we set the scoring flag
                        lda     #1
                        sta     hasScored                                      ; The active score can stop flashing
                        pla                                                    ; Get this event's points back
                        clc                                                    ; Start with no carry from earlier arithmetic
                        adc     zScore                                         ; Add them to the low 16 bits
                        sta     zScore                                         ; Keep the sum even if it wrapped
                        bcc     asCheck                                        ; No carry, the high word stays the same
                        inc     scoreHigh                                      ; Count the wrap in the upper half
                        bne     asCheck                                        ; Only zero here means both words wrapped
; Saturate on 32-bit overflow. The last threshold has already paid.
                        dec     scoreHigh                                      ; Back up from $0000 to $FFFF
                        lda     #$FFFF                                         ; Set the low word to its maximum as well
                        sta     zScore
                        rts                                                    ; There can be no more bonus thresholds

; Compare unsigned 32-bit values from the high end. A different high word
; settles it immediately. We only need the low words on a tie.
asCheck                 lda     scoreHigh                                      ; Start with the upper half of the score
                        cmp     nextBonus+2                                    ; Compare it with the upper half of the goal
                        bcc     asDone                                         ; Below the next award
                        bne     asAward                                        ; Above it, even if the low word is smaller
                        lda     zScore                                         ; High words match, so check the rest
                        cmp     nextBonus
                        bcc     asDone                                         ; Only a smaller low word misses the bonus
asAward                 lda     nextBonus                                      ; Check both halves of the threshold for zero
                        ora     nextBonus+2
                        beq     asDone                                         ; Zero marks the end of the bonus schedule
                        lda     zLives                                         ; Can we fit another ship?
                        cmp     #$FFFF
                        beq     asBomb                                         ; Keep a full stock from rolling back to zero
                        inc     zLives                                         ; Give the player a ship now
asBomb                  lda     zSmart                                         ; Check smart bombs independently
                        cmp     #$FFFF
                        beq     asNext                                         ; Still advance the goal if both stocks are full
                        inc     zSmart                                         ; Give one bomb along with the ship
asNext                  lda     nextBonus                                      ; Move on even if we hit the goal exactly
                        clc
                        adc     #BONUS_POINTS                                  ; Another 10000 points to the next pair
                        sta     nextBonus
                        bcc     asCheck                                        ; Check again in case we passed several goals
                        inc     nextBonus+2                                    ; Carry the addition into the high word
                        bne     asCheck                                        ; A nonzero high word still leaves a valid goal
                        stz     nextBonus                                      ; Overflow, make both words zero to stop awards
asDone                  rts

; Start a match from any page in the attract loop. Set up one live player
; first. For a two-player match save that same starting position for player
; two before either ship moves.
startGame               entry
                        stz     activePlayer                                   ; Player one uses offset 0, player two uses 2
                        lda     #1
                        sta     newPanels                                      ; Draw fresh score and stock panels
                        stz     zLastOver                                      ; No GAME OVER lettering to erase
                        stz     turnLeft                                       ; No turn announcement running yet
                        stz     turnPainted                                    ; No old name left on the playfield
                        stz     twoPlayer                                      ; Assume solo until we see a 2
                        stz     turnDelay                                      ; Cancel the game over delay
                        stz     zAlive                                         ; No landers or mutants in flight
                        lda     zPressed                                       ; Look only at fresh key presses
                        bit     #IN_START                                      ; Test 1 first so it wins a simultaneous press
                        bne     sgSolo                                         ; BIT leaves the key mask intact
                        and     #IN_TWO                                        ; Did the player press 2?
                        beq     sgSolo
                        inc     twoPlayer                                      ; Enable alternating turns
sgSolo                  anop
                        stz     zScore                                         ; Zero both halves of the new score
                        stz     scoreHigh
                        lda     #BONUS_POINTS                                  ; First ship and bomb at 10000
                        sta     nextBonus                                      ; The first goal fits in the low word
                        stz     nextBonus+2                                    ; Clear the high word for later goals
                        stz     zGameOver                                      ; Leave the game over state
                        stz     zTally                                         ; No wave bonus in progress
                        stz     zRevealed                                      ; No survivors counted yet
                        stz     zShotCycle                                     ; Restart the sequence of laser colours
                        lda     #3                                             ; Each player starts with three of each
                        sta     zLives                                         ; Include the ship about to fly
                        sta     zSmart                                         ; All three bombs are available
                        stz     smartAge                                       ; No reduced detail left from an earlier sweep
                        stz     smartActive                                    ; No smart bomb in progress

; Give each kind of random choice its own seed. Rolling for a bomb drop
; advances the bomber sequence without changing where the next jump
; takes us.
                        lda     #$B51D
                        sta     jumpSeed                                       ; Seed the hyperspace choices
                        stz     zBombers                                       ; Wave one starts without bombers
                        stz     zPods                                          ; No pods yet
                        stz     zSwarmers                                      ; No swarmers carried over
                        lda     #$8243
                        sta     zPodSeed                                       ; Start the pod and swarmer sequence
                        lda     #$BCD1
                        sta     zBomberSeed                                    ; Separate rolls for the bomber formation
                        lda     #$417B
                        sta     zBaitSeed                                      ; Start the baiter sequence
                        jsr     waveInit                                       ; Restore the planet, wave one and ten humans
                        ldx     #HUMAN_START                                   ; Skip over the 15 lander slots
sgHuman                 lda     firstX-HUMAN_START,x                           ; Subtract the slot base to read firstX from 0
                        sta     sprX,x                                         ; Store this person's world position
                        stz     humanState,x                                   ; WALKING is state 0
                        inx
                        inx                                                    ; Each position and state takes one word
                        cpx     #SPR_END                                       ; Stop at the first bomber slot
                        bcc     sgHuman                                        ; Place all ten people
                        lda     twoPlayer
                        beq     sgPlace                                        ; No second player to save in a solo game
                        ldx     #2                                             ; Use the second word in each saved pair
                        jsr     saveTurn                                       ; Give player two the same fresh start
sgPlace                 bra     beginTurn                                      ; Skip the table and bring in the first ship
; Starting X positions around the world
firstX                  dc      i2'14,174,272,535,987,1226,1504,1760,2130,2390'

; Keep score, lost humans and the surviving enemy count. Leave all
; renderer caches intact until their last old footprints are erased.
respawn                 lda     zAlive                                         ; Count the survivors already in flight
                        clc
                        adc     zPending                                       ; Include groups that have yet to arrive
                        sta     zPending                                       ; They all have to enter again
                        lda     zMutants                                       ; Mutants are included in that total
                        sta     zQueuedMutants                                 ; They return with the first group
; Cocoa INIT_LEVEL announces each two-player turn. INIT_NEW_LEVEL
; resets the scoring flag as well, without a player announcement.
beginTurn               lda     twoPlayer
                        beq     placeShip                                      ; Skip the name when playing alone
                        lda     #120                                           ; Two seconds at 60 updates a second
                        sta     turnLeft                                       ; Count down while the player is flying
placeShip               stz     hasScored                                      ; Flash the score until the first points
                        jsr     clearAwards                                    ; Retire any rescue captions
                        jsr     playerInit                                     ; Reset position, facing, speed and camera
                        stz     zDebris                                        ; End the planet breakup if one was running
                        jsr     resetBombers                                   ; Schedule surviving bombers
                        jsr     resetPods                                      ; Bring surviving pods and swarmers back too
                        jsr     resetBaiters                                   ; Start a fresh delay and clear the old hunters
                        stz     zAlive                                         ; All surviving landers are pending now
                        stz     zSpawnEnd                                      ; Allocate again from the first slot
                        stz     zLanderFrame                                   ; Return to the first lander pose
                        lda     zWave                                          ; Base the walking pattern on the wave
                        eor     #$2344                                         ; Mix the wave number with a fixed seed
                        sta     zWalkSeed                                      ; Walkers get their own random sequence
                        stz     zWalkClock                                     ; Begin a new walking interval
                        lda     zPending                                       ; Is there a group to bring in?
                        beq     rsReset                                        ; Leave the timer at zero if the sky is empty
                        lda     #120                                           ; Wait two seconds for the first arrivals
rsReset                 sta     zArrival                                       ; waveStep counts this down each update
                        ldx     #0                                             ; Start with the first lander slot
rsLander                stz     landState,x                                    ; Make the slot inactive
                        stz     mutantFrame,x                                  ; No mutant art attached to it
                        stz     landFrac,x                                     ; Discard any fraction of a horizontal step
                        stz     landYFrac,x
                        stz     landTarget,x                                   ; Free any reserved human
                        stz     landWait,x                                     ; Cancel the old flight timer
                        inx
                        inx                                                    ; Advance by a word in every parallel table
                        cpx     #HUMAN_START                                   ; Human slots follow the last lander
                        bcc     rsLander                                       ; Reuse X below once it reaches the humans
rsHuman                 stz     sprTimer,x                                     ; Remove any old human explosion
                        lda     humanState,x                                   ; Was this person lost on the last life?
                        cmp     #LOST
                        beq     rsNext                                         ; A new ship cannot bring them back
                        stz     humanState,x                                   ; Survivors return to WALKING
                        stz     fallTicks,x                                    ; Cancel any fall in progress
                        stz     fallPhase,x                                    ; Discard the part of a pixel already fallen
                        jsr     startWalker                                    ; Stand them on the ridge at their current X
rsNext                  inx
                        inx                                                    ; Move on to the next human
                        cpx     #SPR_END
                        bcc     rsHuman                                        ; Continue to the last survivor or empty slot
                        rts

; Save only what survives a respawn. Count live and pending
; landers together (including mutants). Keep each walker's X
; and whether the walker was lost. Do not save actor slots or
; framebuffer erase records.
; X selects one of two words in each table. A slot number would be 0 or 1,
; but the 65816 adds X as a byte offset, so we use 0 or 2.
saveTurn                lda     zAlive                                         ; Begin with the number already flying
                        clc
                        adc     zPending                                       ; Add those still due to arrive
                        sta     savedFleet,x                                   ; Keep a single count for the next life
                        lda     zScore
                        sta     savedScore,x                                   ; Low word of this player's score
                        lda     scoreHigh
                        sta     savedHigh,x                                    ; High word goes into a separate pair
                        lda     nextBonus
                        sta     savedBonus,x                                   ; Save the next bonus as well as the score
                        lda     nextBonus+2
                        sta     savedBonusHi,x                                 ; It can grow past 65535 just like the score
                        lda     zLives
                        sta     savedLives,x                                   ; Ship lost on impact has already been deducted
                        lda     zSmart
                        sta     savedSmart,x                                   ; Keep unspent bombs
                        lda     zWave
                        sta     savedWave,x                                    ; Remember which wave to resume
                        lda     zMutants
                        sta     savedMutants,x                                 ; How many of savedFleet are mutants?
                        lda     zBombers
                        sta     savedBombers,x                                 ; Include bombers still waiting to enter
                        lda     zPods
                        sta     savedPods,x                                    ; Unopened pods
                        lda     zSwarmers
                        sta     savedSwarmers,x                                ; Released swarmers survive a turn change
                        lda     zGone
                        sta     savedGone,x                                    ; Each player can lose the planet independently
                        lda     zHumans
                        sta     savedHumans,x                                  ; Total still eligible for the wave bonus

; Pause these six random sequences along with the turn. The other player
; will draw from their own copies.
                        lda     zRandom
                        sta     savedRandom,x                                  ; Lander movement and arrivals
                        lda     zFireSeed
                        sta     savedFire,x                                    ; Lander and mutant firing delays
                        lda     zBomberSeed
                        sta     savedBomberSeed,x                              ; Bomber formation and drops
                        lda     zPodSeed
                        sta     savedPodSeed,x                                 ; Pod and swarmer movement
                        lda     zBaitSeed
                        sta     savedBaitSeed,x                                ; Baiter choices
                        lda     jumpSeed
                        sta     savedJump,x                                    ; Hyperspace destinations and survival
                        jsr     humanBase                                      ; Change from a player offset to table indices
stHuman                 lda     sprX,x                                         ; Read one human from the live actor tables
                        sta     savedX,y                                       ; Keep the world X where the walk will resume
                        lda     humanState,x
                        sta     savedState,y                                   ; placeShip needs to know who was lost
                        iny
                        iny                                                    ; Next word in this player's saved list
                        inx
                        inx                                                    ; Next slot in the live actor tables
                        cpx     #SPR_END
                        bcc     stHuman                                        ; Include lost slots so the indices stay paired
                        rts

; Return X at the first live human and Y at this player's saved list. Ten
; words per player makes the second list start 20 bytes into savedX and
; savedState.
humanBase               ldy     #0                                             ; Assume player one's list
                        cpx     #0                                             ; Check the player offset passed by the caller
                        beq     hbFirst                                        ; Zero already picks the right list
                        ldy     #SPR_END-HUMAN_START                           ; Skip all ten of player one's words
hbFirst                 ldx     #HUMAN_START                                   ; Both players share the same live slots
                        rts

; A turn change swaps the saved values through one set of working tables.
; The screen still shows the outgoing player. Keep the old drawing addresses
; until the beam chase can erase them safely.
switchTurn              ldx     activePlayer                                   ; Which player is leaving?
                        jsr     saveTurn                                       ; Park that turn before reusing any live state
                        lda     activePlayer                                   ; Reload the offset since saveTurn used X
                        eor     #2                                             ; Flip bit 1 to swap 0 and 2
                        sta     activePlayer                                   ; Scores and controls now belong to this player
                        tax                                                    ; Use the new offset for every saved pair
                        lda     savedFleet,x                                   ; Retrieve the surviving landers and mutants
                        sta     zPending                                       ; Queue all of them for a fresh arrival
                        lda     savedScore,x
                        sta     zScore                                         ; Bring back the low score word
                        lda     savedHigh,x
                        sta     scoreHigh                                      ; Complete the 32-bit score
                        lda     savedBonus,x
                        sta     nextBonus                                      ; Resume progress toward the next 10000
                        lda     savedBonusHi,x
                        sta     nextBonus+2                                    ; Restore the high half of that threshold
                        lda     savedLives,x
                        sta     zLives                                         ; Ships left including the one about to enter
                        lda     savedSmart,x
                        sta     zSmart                                         ; Restore this player's bomb supply
                        lda     savedWave,x
                        sta     zWave                                          ; Use the right difficulty and scanner colour
                        lda     savedMutants,x
                        sta     zMutants                                       ; This many of the returning fleet are mutants
                        lda     savedBombers,x
                        sta     zBombers                                       ; Resume with just the surviving bombers
                        lda     savedPods,x
                        sta     zPods                                          ; Bring back the unopened pods
                        lda     savedSwarmers,x
                        sta     zSwarmers                                      ; Include swarmers from pods already opened
                        lda     savedGone,x
                        sta     zGone                                          ; Restore the state of the planet
                        lda     savedHumans,x
                        sta     zHumans                                        ; Match the count to the human slots below
                        lda     savedRandom,x
                        sta     zRandom                                        ; Continue the player's lander rolls
                        lda     savedFire,x
                        sta     zFireSeed                                      ; Resume their firing sequence
                        lda     savedBomberSeed,x
                        sta     zBomberSeed                                    ; Restore bomber choices
                        lda     savedPodSeed,x
                        sta     zPodSeed                                       ; Resume pod and swarmer rolls
                        lda     savedBaitSeed,x
                        sta     zBaitSeed                                      ; Restore baiter choices
                        lda     savedJump,x
                        sta     jumpSeed                                       ; Pick up their hyperspace sequence
                        jsr     humanBase                                      ; X selects live slots, Y selects saved words
rtHuman                 lda     savedX,y                                       ; Start at the incoming player's list
                        sta     sprX,x                                         ; Put this human back at the saved world X
                        lda     savedState,y
                        sta     humanState,x                                   ; Preserve losses until the next match
                        iny
                        iny                                                    ; Next saved record
                        inx
                        inx                                                    ; Next live slot
                        cpx     #SPR_END
                        bcc     rtHuman                                        ; Restore all ten positions and states
; The returning player's panel still shows these values. Restore
; the HUD cache before adding any deferred wave bonus.
                        lda     zScore
                        sta     zLastScore                                     ; Cache what the score panel already shows
                        lda     scoreHigh
                        sta     lastScoreHigh                                  ; Include the high digits
                        lda     zLives
                        sta     zLastLives                                     ; The waiting player's panel showed all ships
                        lda     zSmart
                        sta     lastSmart                                      ; Record the displayed bomb count
                        stz     zGameOver                                      ; The incoming player can fly again
                        stz     zRevealed                                      ; Clear any previous survivor count
                        lda     zMutants
                        sta     zQueuedMutants                                 ; Mutants lead the returning fleet
                        jsr     beginTurn                                      ; Set up the ship and announce the turn
                        lda     zPending                                       ; Did this player leave any enemies behind?
                        ora     zBombers                                       ; A bomber still counts even before it enters
                        ora     zPods                                          ; So does a pod
                        ora     zSwarmers                                      ; Check released swarmers separately
                        bne     rtPlay                                         ; Any of them means the wave continues
; A clear on the fatal update belongs to the returning player. A
; pending planet loss must still run before a zero-survivor tally.
                        lda     zHumans                                        ; A survivor means we can count the bonus
                        ora     zGone                                          ; No survivors is fine if the planet is gone
                        beq     rtPlay                                         ; Otherwise let the planet break up first
                        jmp     startTally                                     ; Resume with the bonus owed from the last life
rtPlay                  jmp     csPlace                                        ; Project this player's opening view

; Resolve contact before a laser can remove a rammer. Latch impacts
; for the whole update, then charge exactly one life after laser hits.
combatStep              entry
                        lda     zCamX                                          ; Remember where the last picture was drawn
                        sta     zOldCam                                        ; Erasing the ridge needs the old camera
                        lda     zGone                                          ; A turn change may bring the planet back
                        sta     oldGone                                        ; Preserve the outgoing planet for the renderer
                        stz     zHit                                           ; Start a fresh count of impacts
                        lda     smartAge                                       ; Still thinning fragments after a smart bomb?
                        beq     csDebris                                       ; Skip that timer if full detail is back
                        dec     smartAge                                       ; Age the effect once for all explosions
csDebris                lda     zDebris                                        ; Is the ground still breaking up?
                        beq     csGame
                        dec     zDebris                                        ; Advance the flash or the flying debris
csGame                  lda     zGameOver                                      ; Has afterGame finished an eliminated turn?
                        beq     csDeath                                        ; No, check for a ship explosion
                        jmp     switchTurn                                     ; The other player is waiting to fly
csDeath                 lda     zDeath                                         ; How much longer do the sparks have?
                        beq     csFly                                          ; A live ship can take input
                        dec     zDeath                                         ; Count down once per update
                        bne     csHold                                         ; Keep the world moving behind the sparks
                        stz     zSparkNext                                     ; No new sparks, the old list still needs erasing
                        lda     twoPlayer
                        beq     csSolo                                         ; Solo play keeps the same pilot
                        lda     activePlayer                                   ; Look at the other player's saved life count
                        eor     #2                                             ; Swap the two possible word offsets
                        tax
                        lda     savedLives,x                                   ; Does that player still have a ship?
                        beq     csSolo                                         ; If out, let the current player continue
                        lda     zLives                                         ; Check our stock after all delayed awards
                        beq     csOver                                         ; Show GAME OVER before giving up the controls
                        jmp     switchTurn                                     ; Both still playing, alternate now
csSolo                  lda     zLives                                         ; Only one player can still be in the game
                        beq     csOver                                         ; No ships left for that player either

; A ram can destroy the last enemy and the ship together. Wait for the
; ship's burst to finish before choosing a respawn or the wave bonus.
; Baiters never figure in the decision.
                        lda     zAlive                                         ; Any landers or mutants still flying?
                        ora     zPending                                       ; Include those yet to arrive
                        ora     zBombers                                       ; Bombers count even before they appear
                        ora     zPods                                          ; Unopened pods keep the wave alive
                        ora     zSwarmers                                      ; So do the swarmers they let out
                        beq     csClear                                        ; All five counts zero means a clear
                        jsr     respawn                                        ; Otherwise put the fleet back into the queue
csPlace                 jsr     moveHumans                                     ; Settle the walkers for the opening picture
                        jsr     projectActors                                  ; Turn world positions into screen positions
                        jmp     prepareShots                                   ; Set up the hull and beam bounds for drawing

; Retire the last moving picture before the game over hold. The main loop
; takes over the delay and any initials entry on the next update.
csOver                  stz     turnLeft                                       ; Drop any unfinished turn announcement
                        lda     #180                                           ; Show GAME OVER for three seconds
                        sta     turnDelay
                        jsr     clearFire                                      ; Retire bombs, enemy bolts and lasers
                        jsr     resetBaiters                                   ; No pursuing baiters between turns
                        inc     zGameOver                                      ; Tell the main loop to hold the scene
                        jmp     prepareShots                                   ; Keep the last erase in the normal drawing pass

; During a death burst the ship is gone but the world carries on. Finish any
; pending pod releases and awards before deciding whose turn is next.
csHold                  jsr     moveHumans                                     ; Walkers and falling humans keep moving
                        jsr     waveStep                                       ; Advance the enemy states and timers
                        jsr     prepareShots                                   ; Save the old ship bounds first
                        jsl     planSparks                                     ; Extend the new bounds to include the sparks
                        rts
csClear                 lda     zHumans                                        ; Any humans to count on this clear?
                        beq     csPlanet                                       ; Check for a planet loss before tallying zero
                        jmp     startTally                                     ; Go straight to the survivor bonus
csFly                   lda     zHyper                                         ; Is the ship coming out of hyperspace?
                        beq     csCheck                                        ; No jump, check the wave display
                        jsr     jumpStep                                       ; Age the pieces and test for re-entry
                        bcc     csCheck                                        ; Carry clear means the ship came back safely
                        bra     csPlan                                         ; Still waiting or the jump failed, check zHit
csCheck                 lda     zTally                                         ; Are we already presenting the bonus?
                        beq     csPlanet
                        jmp     tallyStep                                      ; Advance the captions and survivor count
csPlanet                lda     zHumans                                        ; Has the last human gone?
                        ora     zGone                                          ; Has that loss already cost us the planet?
                        bne     csActive                                       ; Only two zeroes require a new breakup
                        jsr     losePlanet                                     ; Convert the landers before testing for a clear
csActive                lda     zAlive                                         ; Check the wave roster before taking input
                        ora     zPending                                       ; Future arrivals still count
                        ora     zBombers
                        ora     zPods                                          ; A pod may release eight more enemies
                        ora     zSwarmers
                        beq     clearHold                                      ; Hold the ship still while effects finish

; P and Q can be pressed together. Sweep the departure view before
; playerStep moves the camera. Run the remaining collision tests at the
; destination, with the current positions of all the actors.
                        lda     zPressed                                       ; Which keys went down this update?
                        bit     #IN_SMART                                      ; Fresh press of P?
                        beq     csMove
                        jsr     smartBomb                                      ; Spend a bomb if one is available
csMove                  jsr     playerStep                                     ; Move or jump, then handle the player's lasers
                        jsr     moveHumans                                     ; A human freed by P can start falling now
                        jsr     waveStep                                       ; Move the enemies and project them into view
                        jsr     scheduleBaiter                                 ; Let a lander arrival reset the baiter clock
                        jsr     advanceBolts                                   ; Only bolts already in flight move this time
                        jsr     attack                                         ; Test rams and let visible enemies fire
                        jsr     baiterAttack                                   ; Baiters have their own attack pass
csPlan                  jsr     prepareShots                                   ; Now resolve lasers and plan surviving beams
                        stz     smartActive                                    ; Finish the sweep after all kill processing
                        lda     zHit                                           ; Did anything hit us, even if it died too?
                        beq     csLive
                        jmp     beginDeath                                     ; Charge one ship for the whole update
csLive                  lda     zHyper                                         ; Is the hull still assembling?
                        beq     csDone
                        jsl     planJump                                       ; Plan the pieces in the effects bank
                        rts
csDone                  rts

; Stop flight on a clear. Let bursts and rescue scores finish with
; the ship held still. A simultaneous death takes precedence above.
clearHold               jsr     engineOff                                      ; Stop the engine on a clear
                        jsr     clearFire                                      ; Discard both sides' weapons
                        stz     zThrust                                        ; Switch from thrust to the idle flame
                        jsr     moveHumans                                     ; Allow a last fall or rescue to finish
                        jsr     waveStep                                       ; Keep advancing the remaining bursts
; A final fall can coincide with the last enemy burst. Give the
; loss its next update, then finish the debris before the tally.
                        lda     zDebris                                        ; Wait for the last piece of the landscape
                        ora     awardEnd                                       ; Also let the last point value fade away
                        bne     chWait                                         ; Either one delays the tally
                        lda     zHumans                                        ; Did that last fall cost us the final human?
                        ora     zGone                                          ; If so the planet may still be intact
                        beq     chWait                                         ; Give losePlanet a chance on the next update
                        ldx     #ACTOR_END-2                                   ; Check every slot, starting with the last baiter
chEffects               lda     sprTimer,x                                     ; Is there an effect still counting down?
                        beq     chNext                                         ; No timer here, try the preceding slot
                        cpx     #HUMAN_START                                   ; Landers also use timers for other purposes
                        bcs     chWait                                         ; A busy slot from the humans onward must finish
                        lda     landState,x                                    ; For a lander, check what the timer is for
                        cmp     #EXPLODING
                        beq     chWait                                         ; Let the last enemy explosion play out
chNext                  dex
                        dex                                                    ; Back up one actor
                        bpl     chEffects                                      ; Fall through to startTally after slot zero
; Reveal a survivor every four Cocoa ticks. Hold the final count
; (even zero) for two and a half seconds before the next wave.
startTally              stz     turnLeft                                       ; Cancel any remaining PLAYER ONE or TWO text
                        jsr     resetBaiters                                   ; A baiter can never delay the bonus
                        stz     zRevealed                                      ; Begin with no survivor icons showing
                        bra     reveal                                         ; Pay the first survivor without an initial wait
tallyStep               dec     zTally                                         ; Count down the gap or the final pause
                        bne     chWait                                         ; Hold the display until the clock runs out
                        lda     zRevealed                                      ; How many people have we already paid for?
                        cmp     zHumans
                        bcc     reveal                                         ; Another survivor to show
                        lda     zWave                                          ; Everyone counted, advance the wave number
                        cmp     #$FFFF
                        beq     nextFleet                                      ; Stay at 65535 instead of rolling back to zero
                        inc     zWave
nextFleet               jsr     newBombers                                     ; Choose the bomber count for this wave
                        lda     zBombers                                       ; Three to seven bombers from wave two on
                        dec     a
                        dec     a                                              ; Two fewer pods gives one to five
                        sta     zPods
                        lda     #LANDERS                                       ; A fresh wave always starts with 15 in the fleet
                        sta     zPending                                       ; They will arrive after the ship is placed
                        ldx     zGone                                          ; Has the planet survived?
                        beq     tallyPlace                                     ; Yes, queue ordinary landers
                        sta     zMutants                                       ; Otherwise all 15 will be mutants
                        sta     zQueuedMutants                                 ; Bring them in together
tallyPlace              jsr     placeShip                                      ; Keep score and stock, reset the flight
                        jmp     csPlace                                        ; Project the new scene before handing it back
reveal                  lda     zRevealed                                      ; Count the icons already visible
                        cmp     zHumans
                        bcs     tallyHold                                      ; With no survivors go straight to the pause
                        inc     zRevealed                                      ; Uncover one more person
                        lda     #100                                           ; Each survivor earns 100 points
                        jsr     addScore                                       ; This can earn a ship and bomb too
                        lda     zRevealed                                      ; Did we just pay for the last one?
                        cmp     zHumans
                        bcs     tallyHold                                      ; Start the long pause immediately if we did
                        lda     #8                                             ; Eight updates between successive icons
                        bra     tallyTime
tallyHold               lda     #150                                           ; Hold the finished display for 2.5 seconds
tallyTime               sta     zTally                                         ; The timer also tells drawHUD to hide the ridge
chWait                  jmp     prepareShots                                   ; Keep drawing bounds current while waiting

; A separate stream keeps the targeting and movement rolls independent.
; Seven to 126 original ticks, plus the post-decrement firing tick.
resetFire               entry
                        lda     mutantFrame,x                                  ; Nonzero art offset identifies a mutant
                        bne     rfMutant                                       ; Hunters use a shorter delay
rfRoll                  lda     zFireSeed                                      ; Get the last number in the firing sequence
                        asl     a
                        asl     a                                              ; Two shifts multiply it by four
                        clc
                        adc     zFireSeed                                      ; Add the original to make five times the seed
                        inc     a                                              ; Add one and keep the low 16 bits
                        sta     zFireSeed                                      ; Save this number for the next roll
                        xba                                                    ; Bring the upper byte down for the draw
                        and     #127                                           ; Try a number from 0 to 127
                        cmp     #120
                        bcs     rfRoll                                         ; Reject 120..127 rather than favour low values
                        adc     #8                                             ; Carry is clear, giving 8..127 ticks
                        asl     a                                              ; Two IIgs updates per original tick
                        sta     landFire,x                                     ; Count 16..254 visible updates for this slot
                        rts

; Mutants wait zero to 44 Cocoa ticks plus the firing tick.
rfMutant                lda     zFireSeed                                      ; Use the same sequence as landers
                        asl     a
                        asl     a                                              ; Multiply by four
                        clc
                        adc     zFireSeed                                      ; Add the original once more
                        inc     a
                        sta     zFireSeed                                      ; Save the new seed even if we have to retry
                        xba                                                    ; Use the high byte
                        and     #63                                            ; Try a number from 0 to 63
                        cmp     #45
                        bcs     rfMutant                                       ; Roll again until we get 0..44
                        inc     a                                              ; Include the tick when the mutant fires
                        asl     a                                              ; Convert to 2..90 updates
                        sta     landFire,x                                     ; Reload this hunter's firing clock
                        rts

; Test one axis at a time. If the enemy spans X 50..56, a ship whose left
; edge is at 56 still touches it. At 57 the subtraction goes negative, which
; looks very large to an unsigned compare. One branch therefore rejects
; misses on either side.
attack                  ldx     #0                                             ; Start at the first lander or mutant
atLoop                  lda     landState,x                                    ; Read the enemy's current behaviour
                        cmp     #APPROACH
                        bcc     atNext                                         ; Empty slots and arrivals are harmless
                        cmp     #EXPLODING
                        beq     atNext                                         ; A bursting enemy is harmless too
                        lda     sprView,x                                      ; Use screen X so the world seam is behind us
                        clc
                        adc     #3                                             ; Find the centre of the seven-pixel sprite
                        cmp     #SCREENW
                        bcs     atNext                                         ; Freeze its fire clock if the centre is offscreen
; [lander X, X+7) against the 15x6 hull, never the flame.
                        clc
                        adc     #3                                             ; Another three takes us to the rightmost pixel
                        sec
                        sbc     zShipX                                         ; Measure that pixel from the left of the hull
                        cmp     #SHIP_W+6                                      ; 15 hull pixels plus 6 to reach the enemy edge
                        bcs     atTimer                                        ; Missed horizontally, but it can still fire
                        lda     sprY,x                                         ; Now try the same test vertically
                        clc
                        adc     #7                                             ; Last of eight enemy rows
                        sec
                        sbc     zShipY                                         ; Relative to the top of the hull
                        cmp     #SHIP_H+7
                        bcs     atTimer                                        ; The two boxes missed in Y
                        inc     zHit                                           ; Remember the impact until all tests finish
                        jsr     destroyEnemy                                   ; Release a passenger and award the kill
                        lda     #-1                                            ; A negative drift flags a ram
                        sta     burstDX,x                                      ; Only the player's explosion will be visible
                        bra     atNext                                         ; A rammer gets no parting shot
atTimer                 dec     landFire,x                                     ; Spend one update of visible firing time
                        bne     atNext                                         ; Keep waiting until zero
                        jsr     resetFire                                      ; Pick the next delay even if the pool is full
                        jsr     fireBolt                                       ; Try to launch from this actor
atNext                  inx
                        inx                                                    ; Next lander or mutant
                        cpx     #HUMAN_START
                        bcc     atLoop                                         ; Stop where the human slots begin
                        jmp     swarmAttack                                    ; Finish with pods and swarmers, then return

; WCBullet leads the target by 1.25 seconds. Both centres are in view
; so their screen delta is the shortest world delta even at the seam.
; The projectile then moves in world space with 8 fractional bits.
fireBolt                entry
                        ldy     #0                                             ; Keep the shooter in X, search for a slot in Y
fbSlot                  lda     boltRange,y                                    ; Zero range marks a free bolt
                        beq     fbFree                                         ; Take the first free slot
                        iny
                        iny                                                    ; Advance one word in the eight-slot pool
                        cpy     #BOLT_END
                        bcc     fbSlot                                         ; Try the next bolt
                        rts                                                    ; All busy, skip this shot
fbFree                  lda     #3                                             ; A lander or mutant fires three pixels in
                        cpx     #SWARM_START
                        bcc     fbOrigin                                       ; Use that offset for either
                        lda     #2                                             ; A swarmer is only five pixels wide
                        cpx     #BAITER_START
                        bcc     fbOrigin                                       ; Its centre is at X + 2
                        lda     #5                                             ; A baiter's centre is at X + 5
fbOrigin                sta     zTemp04                                        ; Keep the offset for aiming in screen space
                        clc
                        adc     sprX,x                                         ; Add it to the shooter's world X
                        cmp     #WORLD_W
                        bcc     fbX                                            ; Still inside the world?
                        sbc     #WORLD_W                                       ; Carry is set, subtract one world width
fbX                     sta     boltX,y                                        ; Keep the launch point in world coordinates
                        lda     sprY,x                                         ; Start at the top of the sprite
                        cpx     #SWARM_START
                        bcc     fbLow                                          ; Larger enemies fire from six rows down
                        sec
                        sbc     #4                                             ; Move up four rows for the short sprites
fbLow                   clc
                        adc     #6                                             ; Net offset is 2 for swarmers and baiters
                        sta     boltY,y                                        ; Keep the launch row
                        lda     zShipY                                         ; Aim at the middle of the ship
                        clc
                        adc     #3                                             ; Three rows down from the top
                        sec
                        sbc     boltY,y                                        ; Vertical distance to cover in 75 updates
                        jsr     aim                                            ; Turn that distance into a signed speed
                        sta     boltDY,y                                       ; Save it in units of 1/256 pixel per update
                        lda     zShipX                                         ; Use the ship's screen position for the lead
                        clc
                        adc     #7                                             ; Seven pixels in is the centre of the hull
                        sec
                        sbc     zTemp04                                        ; Allow for the shooter's muzzle offset
                        sec
                        sbc     sprView,x                                      ; Subtract its screen X to get the separation
                        jsr     aim                                            ; How fast if the ship stayed still?
                        sta     zTemp02                                        ; Keep that speed while we work out the lead

; The ship measures speed in 1024ths of a pixel and bolts in 256ths. Divide
; by four without losing the direction. Comparing with $8000 puts the sign
; bit in carry so ROR copies it back into the top bit.
                        lda     zVelocity                                      ; Start with the ship's signed world speed
                        cmp     #$8000                                         ; Carry set for a negative velocity
                        ror     a                                              ; Halve it, keeping leftward motion negative
                        cmp     #$8000                                         ; Copy the sign again before the second shift
                        ror     a                                              ; Now the two speeds use the same units
                        clc
                        adc     zTemp02                                        ; Add the speed needed to close the gap
                        sta     boltDX,y                                       ; Let the bolt lead a moving ship

; A diagonal bolt covers more ground than either axis alone suggests.
; Estimate its speed by adding 3/8 of the shorter step to the longer one.
; That saves a square root each time an enemy fires.
                        jsr     magnitude                                      ; Use the absolute horizontal speed
                        sta     zTemp00                                        ; Save it while we check the vertical part
                        lda     boltDY,y
                        jsr     magnitude                                      ; Drop the sign on that component too
                        cmp     zTemp00                                        ; Which component is larger?
                        bcc     fbSmall                                        ; Y is smaller, so X sets the base cost
                        sta     zTemp01                                        ; Y is the larger one, save it
                        lda     zTemp00                                        ; Leave the smaller speed in A
                        bra     fbCost
fbSmall                 pha                                                    ; Keep the smaller Y speed on the stack
                        lda     zTemp00                                        ; Fetch the larger X speed
                        sta     zTemp01                                        ; Use it as the base cost
                        pla                                                    ; Get Y back for the diagonal adjustment
fbCost                  lsr     a                                              ; Half the smaller component
                        sta     zTemp00                                        ; Keep that half for the addition
                        lsr     a                                              ; A quarter of the smaller component
                        clc
                        adc     zTemp00                                        ; Together they make about three quarters
                        lsr     a                                              ; Halve again for the three-eighths estimate
                        clc
                        adc     zTemp01                                        ; Add that to the larger component
                        beq     fbDone                                         ; Skip a motionless bolt, it could never expire
                        sta     boltCost,y                                     ; Spend this much range per update
                        lda     #128                                           ; Half a pixel in 8-bit fractional units
                        sta     boltFracX,y                                    ; Start halfway to the next X for rounding
                        sta     boltFracY,y                                    ; Do the same in Y
                        lda     #213*256                                       ; Give the bolt 213 pixels of travel
                        sta     boltRange,y                                    ; A positive range makes this slot live
                        inc     zBolts                                         ; Include it in the next movement pass
                        lda     #CUE_ENEMY+SFX_LANDERSHOOT                     ; Start with the ordinary lander shot sound
                        cpx     #BAITER_START
                        bcs     fbSound                                        ; Baiters use that sound too
                        cpx     #SWARM_START
                        bcs     fbSwarm                                        ; A swarmer has its own cue
                        ldy     mutantFrame,x                                  ; Only landers and mutants are left to check
                        beq     fbSound                                        ; Zero means an ordinary lander
                        lda     #CUE_ENEMY+SFX_MUTANTSHOOT                     ; Use the hunter's shot sound
                        bra     fbSound
fbSwarm                 lda     #CUE_ENEMY+SFX_SWARMERSHOOT                    ; Pick the swarmer shot
fbSound                 jmp     queueCue                                       ; Let the sound pass decide which cue wins
fbDone                  rts

; 109/32 approximates 256/75 to within half a pixel of the target
; after 75 updates. Use the magnitude so the rounding is symmetric.
; With a gap of d pixels we want d * 256 / 75 units of speed. Split 109 / 32
; into 3 + 13 / 32. That leaves a few shifts and adds in place of a multiply
; and divide.
aim                     pha                                                    ; Remember which way the bolt should travel
                        jsr     magnitude                                      ; Work with the positive distance d
                        sta     zTemp00                                        ; Keep a copy for the additions
                        asl     a                                              ; 2d
                        clc
                        adc     zTemp00                                        ; 2d + d gives 3d
                        sta     zTemp01                                        ; Save the whole part of the approximation
                        asl     a
                        asl     a                                              ; Two shifts take 3d to 12d
                        clc
                        adc     zTemp00                                        ; Add d once more to get 13d
                        lsr     a                                              ; Five right shifts divide this part by 32
                        lsr     a
                        lsr     a
                        lsr     a
                        lsr     a                                              ; The discarded fraction is below our precision
                        clc
                        adc     zTemp01                                        ; Add back the 3d we saved
                        sta     zTemp00                                        ; Hold the speed while checking direction
                        pla                                                    ; Get the original signed distance
                        bmi     aimNeg                                         ; Targets above or to the left need negative speed
                        lda     zTemp00                                        ; Use the positive result as it stands
                        rts
aimNeg                  lda     zTemp00                                        ; Pick up the speed before reversing its sign
negate                  eor     #$FFFF                                         ; Invert all 16 bits
                        inc     a                                              ; Adding one completes a two's complement negate
                        rts
magnitude               cmp     #$8000                                         ; Bit 15 marks a negative number
                        bcs     negate                                         ; Negate only those values to get the magnitude
                        rts

; New shots start travelling on the next update. Project for drawing
; separately, so scrolling away never deletes a shot behind the ship.
advanceBolts            lda     zBolts                                         ; Any live enemy fire?
                        bne     abStart
                        rts                                                    ; Avoid scanning eight empty slots
abStart                 ldx     #BOLT_END-2                                    ; Start with the last pair of bytes
abLoop                  lda     boltRange,x                                    ; How far can this bolt still travel?
                        beq     abNext                                         ; Free slot, nothing to move
                        sec
                        sbc     boltCost,x                                     ; Spend one step of the travel budget
                        bcc     abEnd                                          ; Not enough range for the step
                        beq     abEnd                                          ; Exactly exhausted counts as finished too
                        sta     boltRange,x                                    ; Still in flight, keep the remaining distance

; Each velocity is a signed word with eight bits after the point. Add the
; old fraction first. A step of three quarters plus a saved half gives one
; whole pixel now and a quarter to carry forward.
                        lda     boltDY,x                                       ; Vertical speed in 256ths of a pixel
                        clc
                        adc     boltFracY,x                                    ; Include the unused part of the last step
                        pha                                                    ; Save the whole sum
                        and     #255                                           ; The low byte is the new fraction
                        sta     boltFracY,x                                    ; Carry it into the next update
                        pla                                                    ; Recover the sum including the whole pixels
                        jsr     signedStep                                     ; Extract a signed pixel step from its high byte
                        clc
                        adc     boltY,x                                        ; Move the top row of the bolt
                        cmp     #PLAY_TOP
                        bcc     abEnd                                          ; Retire it if it enters the HUD
                        cmp     #SCREENH-1                                     ; A two-row bolt needs room below its top row
                        bcs     abEnd                                          ; The second row would be off the display
                        sta     boltY,x                                        ; Save the new row
                        lda     boltDX,x                                       ; Repeat for horizontal travel
                        clc
                        adc     boltFracX,x                                    ; Add the old X fraction before rounding
                        pha                                                    ; Save the full movement
                        and     #255
                        sta     boltFracX,x                                    ; Keep just the fraction for next time
                        pla
                        jsr     signedStep                                     ; Recover whole pixels with the correct sign
                        clc
                        adc     boltX,x                                        ; Move in the world independently of the camera
                        bpl     abRight                                        ; A negative X went off the left edge
                        clc
                        adc     #WORLD_W                                       ; Bring it back in at the right
abRight                 cmp     #WORLD_W                                       ; Did it pass the right edge instead?
                        bcc     abStore
                        sbc     #WORLD_W                                       ; Wrap back to the left edge
abStore                 sta     boltX,x                                        ; Save the wrapped world position
                        sec
                        sbc     zCamX                                          ; Convert it to a distance from the camera
                        bcs     abView                                         ; No borrow, already relative to the view
                        adc     #WORLD_W                                       ; The camera and bolt straddle the seam
abView                  inc     a                                              ; Use the right edge of the two-pixel bolt
                        sec
                        sbc     zShipX                                         ; Measure it from the left of the hull
                        cmp     #SHIP_W+1
                        bcs     abNext                                         ; Misses on either side fail the unsigned test
                        lda     boltY,x                                        ; X overlaps, test the two rows too
                        inc     a                                              ; Select the bottom row
                        sec
                        sbc     zShipY                                         ; Measure from the top of the hull
                        cmp     #SHIP_H+1
                        bcs     abNext                                         ; No contact, leave the bolt in flight
                        inc     zHit                                           ; Count a hit before freeing this slot
abEnd                   stz     boltRange,x                                    ; Zero range lets another shooter reuse it
                        dec     zBolts                                         ; One fewer bolt to move next time
abNext                  dex
                        dex                                                    ; Back up one bolt
                        bmi     abDone                                         ; Stop after the first slot
                        jmp     abLoop                                         ; Jump back across the whole movement routine
abDone                  rts

; Take the integer part of a signed 8.8 step. For example, $FF80 is minus
; half a pixel. Its high byte gives a step of -1 and the low byte keeps the
; other half for the next update.
signedStep              entry
                        xba                                                    ; Bring the integer byte down
                        and     #255                                           ; Clear the old fractional bits now at the top
                        cmp     #128                                           ; Was the sign bit of that byte set?
                        bcc     stDone                                         ; A positive step already has zeroes above it
                        ora     #$FF00                                         ; Extend the minus sign through the high byte
stDone                  rts

; All impacts for this update converge here. Even a failed jump uses the
; same death sequence. Leave the old picture for the renderer to erase after
; the beam passes.
beginDeath              jsr     playDeath                                      ; Start the ship explosion sound
                        jsr     engineOff                                      ; Stop the separate thrust loop
                        stz     zHyper                                         ; Cancel any jump still in progress
                        dec     zLives                                         ; Spend one ship however many hits we counted
                        lda     #DEATH_TICKS                                   ; Keep the explosion going for 90 updates
                        sta     zDeath
                        stz     zVelocity                                      ; Stop the ship in world space
                        stz     zAccel                                         ; Discard the acceleration as well
                        stz     zSlideSpeed                                    ; Stop its slide across the view
                        stz     zThrust                                        ; No flame during the burst
                        jsr     clearFire                                      ; Remove every projectile
                        ldx     #HUMAN_START                                   ; Check the ten people for passengers
bdPeople                lda     humanState,x                                   ; Who was riding on the hull?
                        cmp     #CARRIED
                        bne     bdNext                                         ; Other humans stay in their current state
                        lda     #LOST                                          ; A passenger goes down with the ship
                        sta     humanState,x
                        dec     zHumans                                        ; Remove that person from the survivor count
bdNext                  inx
                        inx                                                    ; Advance one human slot
                        cpx     #SPR_END
                        bcc     bdPeople                                       ; There may be several passengers
                        jsl     startSparks                                    ; Launch all 96 sparks in their own code bank
                        rts

; A death or a wave clear removes all fire. Hyperspace enters below at
; clearLasers so the enemy's shots stay in the world.
clearFire               jsr     clearBombs                                     ; Clear bombs left by the bombers
                        stz     zBolts                                         ; No more active enemy bolts
                        ldx     #BOLT_END-2                                    ; Start at the last of eight slots
bdBolt                  stz     boltRange,x                                    ; Make the slot available by clearing its range
                        dex
                        dex                                                    ; Back up by one word
                        bpl     bdBolt                                         ; Fall through after clearing slot zero

clearLasers             entry
                        stz     zActiveShots                                   ; All six laser slots are available again
                        stz     zBeamEnd                                       ; Discard the planned list of beam words
                        ldx     #SHOT_END-2                                    ; Start with the last player shot
bdLaser                 stz     shotAge,x                                      ; Age zero means there is no live shot here
                        dex
                        dex                                                    ; Keep the old erase addresses for the renderer
                        bpl     bdLaser                                        ; Finish at the first shot slot
                        rts

                        END
