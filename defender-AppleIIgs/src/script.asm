; The rescue shares the SCRIPT bank with the early title animation. Keep
; the command lists here and the pictures in STAMPS. demoPaint reads a word
; from demoIndex for each 30 Hz pose, then uses that offset to walk
; demoScript. Identical poses can share a command list.
TIMELINE                START   SCRIPT                                         ; Assemble the timeline alongside the intro
                        copy    src/sprites/script.asm                         ; Include only the pose index and commands
                        END
